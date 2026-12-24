#include "engine_host.h"

#include "paint/rasterizer.h"
#include "platform/clock.h"
#include "platform/trace.h"
#include "script/idb_store.h"

#include <stdio.h>
#include <string.h>

namespace mh::app {

namespace {

void copyPath(char* output, usize capacity, const char* input)
{
    snprintf(output, capacity, "%s", input ? input : "");
}

void copyText(Vector<char>& output, StringView text)
{
    output.clear();
    output.append(text.data(), text.length());
}

struct TileHeader {
    AtomicRefCount references { 1 };
    u32 bytes { 0 };
};

static_assert(sizeof(TileHeader) <= kMaxAlign);

u32* allocateTilePixels(i32 width, i32 height)
{
    const usize bytes = kMaxAlign + static_cast<usize>(width) * height * sizeof(u32);
    void* block = memory::tryAllocate(Pool::Raster, bytes);
    if (!block)
        return nullptr;
    constructAt<TileHeader>(block)->bytes = static_cast<u32>(bytes);
    return reinterpret_cast<u32*>(static_cast<u8*>(block) + kMaxAlign);
}

TileHeader& tileHeader(u32* pixels)
{
    return *reinterpret_cast<TileHeader*>(reinterpret_cast<u8*>(pixels) - kMaxAlign);
}

AtomicRefCount& tileReferences(u32* pixels)
{
    return tileHeader(pixels).references;
}

void copyTileOutside(u32* destination, const u32* source, i32 width, i32 height, const paint::PixelRect& region)
{
    const i32 left = clamp(region.x0, 0, width), right = clamp(region.x1, left, width);
    const i32 top = clamp(region.y0, 0, height), bottom = clamp(region.y1, top, height);
    const auto copy = [&](i32 x, i32 y, i32 count) {
        const usize offset = static_cast<usize>(y) * width + x;
        memcpy(destination + offset, source + offset, static_cast<usize>(count) * sizeof(u32));
    };
    copy(0, 0, top * width);
    for (i32 y = top; y < bottom; ++y) {
        copy(0, y, left);
        copy(right, y, width - right);
    }
    if (bottom < height)
        copy(0, bottom, (height - bottom) * width);
}

bool sameArea(const paint::PixelRect& a, const paint::PixelRect& b)
{
    return a.x0 == b.x0 && a.y0 == b.y0 && a.x1 == b.x1 && a.y1 == b.y1;
}

paint::PixelRect tileDamage(const PageState& state, const TileImage& tile)
{
    const paint::PixelRect everything { 0, 0, max(tile.width(), 1), max(tile.height(), 1) };
    float scale = tile.scale;
    if (state.scene) {
        const paint::ScenePlane* plane = state.scene->plane(tile.planeId());
        if (!plane || !sameArea(plane->tileArea(tile.column, tile.row, tile.size, tile.scale), tile.area))
            return everything;
        scale *= plane->resolution;
    }
    const paint::PaintDamage* damage = state.damageFor(tile.planeId());
    if (!damage)
        return {};
    const paint::PixelRect cell = damage->tileRegion(tile.column, tile.row, tile.size, scale);
    if (cell.isEmpty())
        return {};
    const i32 x = tile.area.x0 - tile.column * tile.size, y = tile.area.y0 - tile.row * tile.size;
    const paint::PixelRect region { max(cell.x0 - x, 0), max(cell.y0 - y, 0),
        min(cell.x1 - x, tile.width()), min(cell.y1 - y, tile.height()) };
    return region.isEmpty() ? paint::PixelRect {} : region;
}

}

const paint::PaintDamage* PageState::damageFor(u32 plane) const
{
    if (plane == paint::kDocumentPlane)
        return &documentDamage;
    if (plane == paint::kFixedPlane)
        return &fixedDamage;
    for (const PlaneDamage& entry : planeDamage) {
        if (entry.plane == plane)
            return &entry.damage;
    }
    return nullptr;
}

EngineHost::EngineHost(HostListener& listener, bool compositeFixed, bool compositeLayers)
    : m_listener(listener)
    , m_compositeFixed(compositeFixed || compositeLayers)
    , m_compositeLayers(compositeLayers)
    , m_transport(m_resolver, m_tls)
    , m_cache(m_loop)
    , m_bytecodeCache(m_loop)
    , m_network { m_loop, m_resolver, m_tls, m_transport.connections(), StringView(), StringView(), &m_cookies, &m_hsts, &m_cache }
    , m_page(m_network, m_fonts, *this, &m_scripts, m_compositeFixed)
{
    m_network.transport = &m_transport;
}

EngineHost::~EngineHost()
{
    shutdown();
    for (HostMessage& message : m_messages) {
        if (message.type == MessageType::Tile)
            releaseTile(message.tile);
    }
}

void EngineHost::storagePath(const char* name, char* output, usize capacity) const
{
    snprintf(output, capacity, "%s/%s", m_dataDirectory, name);
}

bool EngineHost::start(const char* dataDirectory, const char* cacheDirectory, StringView userAgent, StringView acceptLanguage, const page::Screen& screen)
{
    if (m_running)
        return true;
    copyPath(m_dataDirectory, sizeof(m_dataDirectory), dataDirectory);
    copyPath(m_cacheDirectory, sizeof(m_cacheDirectory), cacheDirectory);
    copyText(m_userAgent, userAgent);
    copyText(m_acceptLanguage, acceptLanguage);
    m_network.userAgent = StringView(m_userAgent.data(), m_userAgent.size());
    m_network.acceptLanguage = StringView(m_acceptLanguage.data(), m_acceptLanguage.size());
    m_initialScreen = screen;
    if (!m_loop.initialize())
        return false;
    if (!m_transport.start(m_network.userAgent, m_network.acceptLanguage))
        return false;
    m_rasterClosing = false;
    for (usize i = 0; i < kRasterWorkers; ++i) {
        if (!m_rasterThreads[i].start(&rasterMain, this, 1u << 20, i == 0 ? "matterhorn.rast0" : "matterhorn.rast1")) {
            stopRaster();
            m_transport.stop();
            return false;
        }
    }
    m_running = m_thread.start(&threadMain, this, kThreadStackSize, "matterhorn.engine");
    if (!m_running) {
        stopRaster();
        m_transport.stop();
    }
    return m_running;
}

void EngineHost::shutdown()
{
    if (!m_running)
        return;
    {
        platform::MutexLocker locker(m_mutex);
        m_closing = true;
        m_dialogCondition.broadcast();
        m_resumeCondition.broadcast();
    }
    postNavigationCommand(CommandType::Quit);
    stopRaster();
    m_thread.join();
    m_rasterScene = {};
    m_rasterRequest = {};
    m_activeRasterScene = {};
    m_activeRasterRequest = {};
    m_activeRasterCursor = 0;
    m_rasterPending = false;
    clearRasterTiles();
    m_running = false;
}

void EngineHost::threadMain(void* opaque)
{
    EngineHost& host = *static_cast<EngineHost*>(opaque);
    const bool monitored = platform::trace::startMonitor();
#if MH_HAS_CPU_SAMPLER
    platform::CpuSampler sampler;
    if (monitored)
        sampler.startForCurrentThread();
#endif
    memory::ThreadCache memoryCache;
    i64 now;
    char path[600];
    {
        platform::trace::Scope startup("engine.init", 0, {}, true);
        host.m_fonts.preloadPlatformFonts();
        const char* const protocols[] = { "h2", "http/1.1", nullptr };
        {
            platform::trace::Scope timing("tls.init", 0, {}, true);
            net::initializeTls();
            host.m_resolver.start();
            host.m_tls.initialize(protocols);
        }
        now = platform::wallClockSeconds();
        host.storagePath("cookies", path, sizeof(path));
        host.m_cookies.load(path, now);
        host.storagePath("hsts", path, sizeof(path));
        host.m_hsts.load(path, now);
        {
            platform::trace::Scope timing("cache.open", 0, {}, true);
            if (!host.m_cacheDirectory[0] || !host.m_cache.openOnDisk(host.m_cacheDirectory, kDiskCacheCapacity))
                host.m_cache.openInMemory(kDiskCacheCapacity / 4);
#if defined(__APPLE__)
            constexpr usize bytecodeCapacity = 8 * net::HttpCache::kMaximumEntrySize;
            int length = snprintf(path, sizeof(path), "%s/bytecode", host.m_cacheDirectory);
            if (!host.m_cacheDirectory[0] || length <= 0 || static_cast<usize>(length) >= sizeof(path)
                || !host.m_bytecodeCache.openOnDisk(path, bytecodeCapacity)) {
                host.m_bytecodeCache.openInMemory(2u << 20);
                platform::trace::event("js.cache.fallback", 0, "capacity=%zu", host.m_bytecodeCache.capacity());
            }
            host.m_network.bytecodeCache = &host.m_bytecodeCache;
#endif
        }
        host.m_scripts.initialize(host.m_cacheDirectory, host.m_dataDirectory);
        host.m_activePage->setScreen(host.m_initialScreen);
    }
    host.m_loop.run();
    host.m_activePage->stop();
    host.m_transport.stop();
    now = platform::wallClockSeconds();
    host.storagePath("cookies", path, sizeof(path));
    host.m_cookies.save(path, now);
    host.storagePath("hsts", path, sizeof(path));
    host.m_hsts.save(path, now);
    host.m_cache.flush();
    host.m_bytecodeCache.flush();
    host.m_resolver.shutdown();
    host.m_loop.runOnce(0);
    script::flushWebStorage(host.m_dataDirectory);
#if MH_HAS_CPU_SAMPLER
    sampler.stop();
#endif
    if (monitored)
        platform::trace::stopMonitor();
}

EngineHost::Command* EngineHost::createCommand(CommandType type)
{
    Command* command = constructAt<Command>(memory::allocate(Pool::Base, sizeof(Command)));
    command->host = this;
    command->type = type;
    return command;
}

void EngineHost::post(Command* command)
{
    {
        platform::MutexLocker locker(m_mutex);
        if (!command->documentId && (command->type == CommandType::Scroll || command->type == CommandType::Tap || command->type == CommandType::DialogKey))
            command->documentId = m_rasterScene.documentId;
        const bool touchMove = command->type == CommandType::Touch && command->touchPhase == page::TouchPhase::Move;
        if (touchMove && m_pendingTouchMove && m_pendingTouchMove->documentId == command->documentId
            && m_pendingTouchMove->contacts.size() + command->contacts.size() <= 128) {
            m_pendingTouchMove->contacts.append(command->contacts.data(), command->contacts.size());
        } else if (command->type == CommandType::Scroll && m_pendingScroll && m_pendingScroll->documentId == command->documentId
            && m_pendingScroll->scroller == command->scroller) {
            m_pendingScroll->x = command->x;
            m_pendingScroll->y = command->y;
        } else {
            const bool scroll = command->type == CommandType::Scroll;
            if (!touchMove)
                m_pendingScroll = scroll ? command : nullptr;
            if (!scroll)
                m_pendingTouchMove = touchMove ? command : nullptr;
            m_loop.post(&runCommand, command);
            return;
        }
    }
    destroyAt(command);
    memory::deallocate(Pool::Base, command, sizeof(Command));
}

void EngineHost::postNavigationCommand(CommandType type)
{
    Command* command = createCommand(type);
    command->interruption = m_scripts.requestInterruption();
    post(command);
}

void EngineHost::runCommand(void* opaque)
{
    Command* command = static_cast<Command*>(opaque);
    EngineHost& host = *command->host;
    if (command->type == CommandType::Scroll
        || (command->type == CommandType::Touch && command->touchPhase == page::TouchPhase::Move)) {
        platform::MutexLocker locker(host.m_mutex);
        if (host.m_pendingScroll == command)
            host.m_pendingScroll = nullptr;
        if (host.m_pendingTouchMove == command)
            host.m_pendingTouchMove = nullptr;
    }
    host.execute(*command);
    destroyAt(command);
    memory::deallocate(Pool::Base, command, sizeof(Command));
}

void EngineHost::loadInput(StringView input)
{
    Command* command = createCommand(CommandType::LoadInput);
    copyText(command->text, input);
    command->interruption = m_scripts.requestInterruption();
    post(command);
}

void EngineHost::launchMiniApp(StringView url)
{
    Command* command = createCommand(CommandType::LaunchMiniApp);
    copyText(command->text, url);
    command->interruption = m_scripts.requestInterruption();
    post(command);
}

void EngineHost::sendMiniAppEvent(u32 documentId, StringView name, StringView json)
{
    if (!documentId || name.isEmpty() || name.length() > script::ScriptDocument::kMaxMiniAppEventName
        || json.length() > script::ScriptDocument::kMaxMiniAppEventPayload)
        return;
    Command* command = createCommand(CommandType::SendMiniAppEvent);
    command->documentId = documentId;
    copyText(command->miniAppEventName, name);
    copyText(command->text, json);
    post(command);
}

void EngineHost::goBack()
{
    postNavigationCommand(CommandType::Back);
}

void EngineHost::goForward()
{
    postNavigationCommand(CommandType::Forward);
}

void EngineHost::reload()
{
    postNavigationCommand(CommandType::Reload);
}

void EngineHost::stopLoading()
{
    postNavigationCommand(CommandType::Stop);
}

void EngineHost::resetPage()
{
    postNavigationCommand(CommandType::Reset);
}

void EngineHost::setScreen(const page::Screen& screen)
{
    Command* command = createCommand(CommandType::Screen);
    command->screen = screen;
    post(command);
}

void EngineHost::setVisible(bool visible)
{
    Command* command = createCommand(CommandType::Visibility);
    command->visible = visible;
    post(command);
}

void EngineHost::suspend()
{
    {
        platform::MutexLocker locker(m_mutex);
        if (m_suspended)
            return;
        m_suspended = true;
    }
    post(createCommand(CommandType::Suspend));
}

void EngineHost::resume()
{
    platform::MutexLocker locker(m_mutex);
    m_suspended = false;
    m_resumeCondition.broadcast();
}

void EngineHost::waitForResume()
{
    platform::trace::event("host.suspend", platform::trace::navigation());
    const u64 start = platform::monotonicMilliseconds();
    {
        platform::MutexLocker locker(m_mutex);
        while (m_suspended && !m_closing)
            m_resumeCondition.wait(m_mutex);
    }
    platform::trace::event("host.resume", platform::trace::navigation(), "suspended_ms=%llu",
        static_cast<unsigned long long>(platform::monotonicMilliseconds() - start));
}

void EngineHost::dialogKey(StringView key, u32 documentId)
{
    Command* command = createCommand(CommandType::DialogKey);
    command->documentId = documentId;
    copyText(command->text, key);
    post(command);
}

void EngineHost::tap(float x, float y, u32 documentId)
{
    Command* command = createCommand(CommandType::Tap);
    command->documentId = documentId;
    command->x = x;
    command->y = y;
    post(command);
}

void EngineHost::touch(page::TouchPhase phase, const page::TouchInput* contacts, usize count, u32 documentId)
{
    if (!count)
        return;
    auto* command = createCommand(CommandType::Touch);
    command->documentId = documentId;
    command->touchPhase = phase;
    command->contacts.append(contacts, count);
    const u64 now = platform::monotonicMicroseconds();
    for (auto& sample : command->contacts) {
        if (!sample.timestamp)
            sample.timestamp = now;
    }
    post(command);
}

void EngineHost::setScrollPosition(float x, float y, u32 documentId, u64 scroller)
{
    Command* command = createCommand(CommandType::Scroll);
    command->scroller = scroller;
    command->documentId = documentId;
    command->x = x;
    command->y = y;
    post(command);
}

void EngineHost::startPan(u32 documentId, u32 identifier, u64 scroller, bool horizontal)
{
    Command* command = createCommand(CommandType::StartPan);
    command->documentId = documentId;
    command->contact = identifier;
    command->scroller = scroller;
    command->horizontal = horizontal;
    post(command);
}

u32 EngineHost::finishPan(u32 documentId)
{
    const u32 pan = ++m_postedPan;
    Command* command = createCommand(CommandType::FinishPan);
    command->documentId = documentId;
    command->pan = pan;
    post(command);
    return pan;
}

void EngineHost::requestTiles(u32 generation, float scale, i32 size, const TileCoordinate* tiles, u32 count, u32 documentId, TileViewport visible)
{
    RasterRequest request;
    request.documentId = documentId;
    request.generation = generation;
    request.visible = visible;
    request.scale = scale;
    request.size = size;
    request.tiles.append(tiles, count);
    platform::MutexLocker locker(m_mutex);
    if (m_rasterClosing)
        return;
    for (const HostMessage& message : m_messages) {
        if (message.type == MessageType::Tile)
            request.discardRendered(message.tile);
    }
    swap(request, m_rasterRequest);
    m_rasterPending = true;
    m_rasterWake.broadcast();
}

void EngineHost::purgeMemory()
{
    post(createCommand(CommandType::Purge));
}

void EngineHost::editTextInput(u32 documentId, u32 session, u32 revision, StringView value, u32 start, u32 end, bool finish, bool submit)
{
    Command* command = createCommand(CommandType::TextInput);
    command->documentId = documentId;
    command->session = session;
    command->revision = revision;
    command->selectionStart = start;
    command->selectionEnd = end;
    command->finish = finish;
    command->submit = submit;
    copyText(command->text, value);
    post(command);
}

void EngineHost::persist()
{
    post(createCommand(CommandType::Persist));
}

void EngineHost::execute(Command& command)
{
    m_scripts.clearInterruption(command.interruption);
    switch (command.type) {
    case CommandType::DialogKey:
        if (command.documentId && (!m_activePage->content() || m_activePage->content()->documentId() != command.documentId))
            break;
        m_activePage->dialogKey(StringView(command.text.data(), command.text.size()));
        break;
    case CommandType::TextInput:
        m_activePage->editTextInput(command.documentId, command.session, command.revision, StringView(command.text.data(), command.text.size()), command.selectionStart, command.selectionEnd, command.finish, command.submit);
        break;
    case CommandType::LaunchMiniApp:
        m_page.launchMiniApp(StringView(command.text.data(), command.text.size()));
        break;
    case CommandType::SendMiniAppEvent:
        m_page.sendMiniAppEvent(command.documentId,
            StringView(command.miniAppEventName.data(), command.miniAppEventName.size()),
            StringView(command.text.data(), command.text.size()));
        break;
    case CommandType::LoadInput:
        m_activePage->loadInput(StringView(command.text.data(), command.text.size()));
        break;
    case CommandType::Back:
        m_activePage->goBack();
        break;
    case CommandType::Forward:
        m_activePage->goForward();
        break;
    case CommandType::Reload:
        m_activePage->reload();
        break;
    case CommandType::Stop:
        m_activePage->stop();
        publishState();
        break;
    case CommandType::Reset:
        m_activePage->reset();
        {
            platform::MutexLocker locker(m_mutex);
            m_rasterScene = {};
            m_rasterRequest = {};
            m_activeRasterScene = {};
            m_activeRasterRequest = {};
            m_activeRasterCursor = 0;
            clearRasterTiles();
            m_rasterPending = true;
            m_rasterWake.broadcast();
        }
        break;
    case CommandType::Screen:
        m_initialScreen = command.screen;
        m_activePage->setScreen(command.screen);
        break;
    case CommandType::Visibility:
        m_activePage->setVisible(command.visible);
        if (!command.visible)
            script::flushWebStorage(m_dataDirectory);
        break;
    case CommandType::Suspend:
        waitForResume();
        break;
    case CommandType::Tap:
        if (command.documentId && (!m_activePage->content() || m_activePage->content()->documentId() != command.documentId))
            break;
        m_activePage->activate(command.x, command.y);
        break;
    case CommandType::Touch:
        m_activePage->touch(command.touchPhase, command.contacts.data(), command.contacts.size(), command.documentId);
        break;
    case CommandType::Scroll:
        if (command.documentId && (!m_activePage->content() || m_activePage->content()->documentId() != command.documentId))
            break;
        if (command.scroller)
            m_activePage->scrollPannedElement(command.scroller, command.x, command.y);
        else
            m_activePage->setScrollPosition(command.x, command.y);
        break;
    case CommandType::StartPan:
        m_activePage->startPan(command.documentId, command.contact, command.scroller, command.horizontal);
        break;
    case CommandType::FinishPan:
        m_finishedPan = command.pan;
        if (m_activePage->content() && m_activePage->content()->documentId() == command.documentId)
            m_activePage->finishPan();
        break;
    case CommandType::Purge:
        m_page.purgeSvgCache();
        m_scripts.collectGarbage();
        m_transport.closeConnections();
        {
            platform::MutexLocker locker(m_mutex);
            ++m_rasterPurgeEpoch;
            clearRasterTiles();
            m_rasterWake.broadcast();
        }
        m_fonts.purge();
        if (!m_cache.isOnDisk())
            m_cache.trim(m_cache.size() / 2);
        if (!m_bytecodeCache.isOnDisk())
            m_bytecodeCache.trim(m_bytecodeCache.size() / 2);
        if (m_compositeLayers) {
            m_compositor.reduceMemory(platform::monotonicMilliseconds());
            publishState();
        }
        if (auto* memoryCache = memory::ThreadCache::current())
            memoryCache->trim();
        break;
    case CommandType::Persist: {
        i64 now = platform::wallClockSeconds();
        char path[600];
        storagePath("cookies", path, sizeof(path));
        m_cookies.save(path, now);
        storagePath("hsts", path, sizeof(path));
        m_hsts.save(path, now);
        m_cache.flush();
        m_bytecodeCache.flush();
        script::flushWebStorage(m_dataDirectory);
        break;
    }
    case CommandType::Quit:
        m_loop.stop();
        break;
    }
}

void EngineHost::rasterMain(void* opaque)
{
    static_cast<EngineHost*>(opaque)->runRaster();
}

void EngineHost::stopRaster()
{
    {
        platform::MutexLocker locker(m_mutex);
        m_rasterClosing = true;
        m_rasterWake.broadcast();
    }
    for (usize i = 0; i < kRasterWorkers; ++i) {
        if (m_rasterThreads[i].isRunning())
            m_rasterThreads[i].join();
    }
}

void EngineHost::runRaster()
{
    text::GlyphCache localGlyphs;
    image::ImageCache localImages { kImageCacheBudget / kRasterWorkers };
    paint::RasterBuffers localBuffers;
    u64 seenPurgeEpoch = 0;
    u32 imageDocument = 0;
    u64 prefetchDeadline = 0;

    for (;;) {
        RasterScene jobScene;
        RasterTile job;
        paint::PixelRect region;
        bool hasTile = false;
        bool isPrefetch = false;
        bool purge = false;

        {
            platform::MutexLocker locker(m_mutex);
            while (!m_rasterClosing && seenPurgeEpoch == m_rasterPurgeEpoch && !m_rasterPending
                && m_activeRasterCursor >= m_activeRasterRequest.tiles.size()) {
                m_rasterWake.wait(m_mutex);
            }
            if (m_rasterClosing)
                return;

            if (seenPurgeEpoch != m_rasterPurgeEpoch) {
                seenPurgeEpoch = m_rasterPurgeEpoch;
                purge = true;
            }

            if (m_rasterPending) {
                m_activeRasterRequest = move(m_rasterRequest);
                m_activeRasterScene = m_rasterScene;
                m_activeRasterCursor = 0;
                m_rasterPending = false;
                for (usize index = m_rasterTiles.size(); index > 0; --index) {
                    TileImage& tile = m_rasterTiles[index - 1].image;
                    if (tile.scale == m_activeRasterRequest.scale && tile.size == m_activeRasterRequest.size)
                        continue;
                    releaseTile(tile);
                    m_rasterTiles.remove(index - 1);
                }

                if (!m_activeRasterScene.list
                    || (m_activeRasterRequest.documentId && m_activeRasterRequest.documentId != m_activeRasterScene.documentId)
                    || (!m_activeRasterRequest.documentId && m_activeRasterRequest.generation != m_activeRasterScene.generation)) {
                    m_activeRasterRequest.tiles.clear();
                } else if (m_compositeFixed) {
                    m_activeRasterRequest.generation = m_activeRasterScene.generation;
                } else if (m_activeRasterRequest.generation != m_activeRasterScene.generation) {
                    m_activeRasterRequest.tiles.clear();
                    const auto& visible = m_activeRasterRequest.visible;
                    for (i32 row = visible.firstRow; row <= visible.lastRow && static_cast<float>(row) * m_activeRasterRequest.size < m_activeRasterScene.height * m_activeRasterRequest.scale; ++row) {
                        for (i32 column = visible.firstColumn; column <= visible.lastColumn && static_cast<float>(column) * m_activeRasterRequest.size < m_activeRasterScene.width * m_activeRasterRequest.scale; ++column)
                            m_activeRasterRequest.tiles.push({ column, row });
                    }
                }
                if (m_activeRasterRequest.tiles.size() > 1)
                    m_rasterWake.broadcast();
            } else if (m_activeRasterScene.generation != m_rasterScene.generation
                || m_activeRasterScene.documentId != m_rasterScene.documentId) {
                if (m_compositeFixed && m_activeRasterCursor < m_activeRasterRequest.tiles.size() && m_rasterScene.list
                    && m_activeRasterScene.documentId == m_rasterScene.documentId) {
                    m_activeRasterScene = m_rasterScene;
                    m_activeRasterRequest.generation = m_rasterScene.generation;
                } else {
                    m_activeRasterCursor = m_activeRasterRequest.tiles.size();
                    m_activeRasterScene = {};
                }
            }

            if (m_activeRasterCursor < m_activeRasterRequest.tiles.size()) {
                const TileCoordinate coordinate = m_activeRasterRequest.tiles[m_activeRasterCursor++];
                jobScene = m_activeRasterScene;
                isPrefetch = coordinate.planeId() == paint::kDocumentPlane && !m_activeRasterRequest.visible.contains(coordinate);
                hasTile = static_cast<bool>(jobScene.list);
                if (m_activeRasterCursor >= m_activeRasterRequest.tiles.size())
                    m_activeRasterScene = {};
                if (hasTile) {
                    const i32 size = m_activeRasterRequest.size;
                    paint::PixelRect area { coordinate.column * size, coordinate.row * size, (coordinate.column + 1) * size, (coordinate.row + 1) * size };
                    if (jobScene.composition) {
                        const paint::ScenePlane* plane = jobScene.composition->plane(coordinate.planeId());
                        area = plane ? plane->tileArea(coordinate.column, coordinate.row, size, m_activeRasterRequest.scale) : paint::PixelRect {};
                    }
                    job.image = { jobScene.generation, m_activeRasterRequest.scale, coordinate.column, coordinate.row, size, nullptr,
                        coordinate.fixed, jobScene.documentId, coordinate.plane, area };
                    job.dirty = { 0, 0, job.image.width(), job.image.height() };
                    takeRasterTile(job);
                    region = job.dirty;
                    job.dirty = {};
                    m_rasterJobs.push(&job);
                }
            }
        }

        if (purge) {
            localGlyphs.clear();
            localImages.clear();
            localBuffers.clear();
        }

        if (!hasTile) {
            prefetchDeadline = 0;
            continue;
        }

        if (imageDocument != jobScene.documentId) {
            localImages.clear();
            imageDocument = jobScene.documentId;
        }

        const bool rendered = region.isEmpty() || renderTile(jobScene, job.image, region, localGlyphs, localImages, localBuffers);
        bool wake = false;
        {
            platform::MutexLocker locker(m_mutex);
            for (usize index = 0; index < m_rasterJobs.size(); ++index) {
                if (m_rasterJobs[index] == &job) {
                    m_rasterJobs.removeUnordered(index);
                    break;
                }
            }
            const bool usable = rendered && !m_rasterClosing && m_rasterScene.documentId == jobScene.documentId
                && seenPurgeEpoch == m_rasterPurgeEpoch;
            const bool delivered = m_compositeLayers ? m_rasterScene.documentId == jobScene.documentId && !m_rasterClosing : usable;
            if (delivered && (m_compositeFixed ? job.dirty.isEmpty() : m_rasterScene.generation == jobScene.generation)) {
                job.image.generation = m_rasterScene.generation;
                if (m_rasterPending)
                    m_rasterRequest.discardRendered(job.image);
                else {
                    m_activeRasterRequest.discardRendered(job.image, m_activeRasterCursor);
                    if (m_activeRasterCursor == m_activeRasterRequest.tiles.size())
                        m_activeRasterScene = {};
                }
                HostMessage message {};
                message.type = MessageType::Tile;
                message.tile = job.image;
                if (job.image.pixels)
                    ++tileReferences(job.image.pixels);
                wake = claimWake();
                m_messages.push(move(message));
            }
            if (usable && m_compositeFixed && job.image.pixels)
                keepRasterTile(move(job));
        }
        releaseTile(job.image);
        if (wake)
            m_listener.hostHasMessages();

        if (!isPrefetch) {
            prefetchDeadline = 0;
        } else {
            u64 now = platform::monotonicMicroseconds();
            if (!prefetchDeadline) {
                prefetchDeadline = now + 8000;
            } else if (now >= prefetchDeadline) {
                platform::MutexLocker locker(m_mutex);
                if (!m_rasterClosing && !m_rasterPending && seenPurgeEpoch == m_rasterPurgeEpoch)
                    m_rasterWake.waitFor(m_mutex, 1);
                prefetchDeadline = platform::monotonicMicroseconds() + 8000;
            }
        }
    }
}

bool EngineHost::renderTile(const RasterScene& scene, TileImage& tile, paint::PixelRect region, text::GlyphCache& glyphs, image::ImageCache& images, paint::RasterBuffers& buffers)
{
    platform::trace::Scope timing("raster.tile", scene.traceNavigation);
    const i32 size = tile.size, width = tile.width(), height = tile.height();
    if (!tile.pixels || tileReferences(tile.pixels).load() > 1) {
        u32* pixels = allocateTilePixels(width, height);
        if (!pixels) {
            glyphs.clear();
            images.clear();
            buffers.clear();
            pixels = allocateTilePixels(width, height);
            if (!pixels) {
                releaseTile(tile);
                return false;
            }
        }
        if (tile.pixels)
            copyTileOutside(pixels, tile.pixels, width, height, region);
        else
            region = { 0, 0, width, height };
        releaseTile(tile);
        tile.pixels = pixels;
    }
    paint::Surface surface { tile.pixels, width, height, width };
    paint::Rasterizer rasterizer(surface, glyphs, images, buffers);
    if (scene.composition) {
        const paint::ScenePlane* plane = scene.composition->plane(tile.planeId());
        if (!plane) {
            releaseTile(tile);
            return false;
        }
        const paint::Transform transform { tile.scale * plane->resolution, -static_cast<float>(tile.area.x0), -static_cast<float>(tile.area.y0) };
        const bool complete = region.x0 <= 0 && region.y0 <= 0 && region.x1 >= width && region.y1 >= height;
        const bool transparent = plane->id != paint::kDocumentPlane && complete;
        platform::trace::event("raster.plane", scene.traceNavigation, "plane=%u width=%.0f height=%.0f column=%d row=%d region=%dx%d generation=%u",
            plane->id, static_cast<double>(plane->bounds.width), static_cast<double>(plane->bounds.height), tile.column, tile.row,
            region.x1 - region.x0, region.y1 - region.y0, scene.generation);
        rasterizer.restrict(region);
        if (transparent)
            rasterizer.beginTransparent();
        else
            rasterizer.clear(plane->id == paint::kDocumentPlane ? scene.canvasColor : 0);
        rasterizer.draw(*scene.composition->list, transform, scene.composition->content(*plane));
        if (transparent && !rasterizer.finishTransparent())
            releaseTile(tile);
        return true;
    }
    paint::Transform transform { tile.scale, -static_cast<float>(tile.column) * size, -static_cast<float>(tile.row) * size };
    rasterizer.restrict(region);
    auto plane = tile.fixed ? paint::PaintPlane::Fixed : (m_compositeFixed ? paint::PaintPlane::Document : paint::PaintPlane::Complete);
    rasterizer.clear(tile.fixed ? 0 : scene.canvasColor);
    rasterizer.draw(*scene.list, transform, tile.fixed ? 0 : scene.scrollX, tile.fixed ? 0 : scene.scrollY, plane);
    return true;
}

void EngineHost::releaseTile(TileImage& tile)
{
    if (tile.pixels)
        releaseTilePixels(tile.pixels);
    tile.pixels = nullptr;
}

void EngineHost::releaseTilePixels(u32* pixels)
{
    TileHeader& header = tileHeader(pixels);
    if (--header.references == 0)
        memory::deallocate(Pool::Raster, &header, header.bytes);
}

void EngineHost::takeRasterTile(RasterTile& tile)
{
    for (usize index = 0; index < m_rasterTiles.size(); ++index) {
        RasterTile& kept = m_rasterTiles[index];
        if (kept.image.column != tile.image.column || kept.image.row != tile.image.row || kept.image.planeId() != tile.image.planeId()
            || kept.image.scale != tile.image.scale || kept.image.size != tile.image.size)
            continue;
        if (sameArea(kept.image.area, tile.image.area)) {
            tile.image.pixels = kept.image.pixels;
            tile.dirty = kept.dirty;
        } else {
            releaseTile(kept.image);
        }
        m_rasterTiles.remove(index);
        return;
    }
}

void EngineHost::keepRasterTile(RasterTile&& tile)
{
    RasterTile replaced;
    replaced.image = tile.image;
    replaced.image.pixels = nullptr;
    takeRasterTile(replaced);
    releaseTile(replaced.image);
    const auto pixels = [](const TileImage& image) { return static_cast<usize>(image.width()) * image.height(); };
    const usize capacity = kRasterTileCapacity * tile.image.size * tile.image.size;
    usize total = pixels(tile.image);
    for (const RasterTile& kept : m_rasterTiles)
        total += pixels(kept.image);
    while (total > capacity && !m_rasterTiles.isEmpty()) {
        total -= pixels(m_rasterTiles.first().image);
        releaseTile(m_rasterTiles.first().image);
        m_rasterTiles.remove(0);
    }
    m_rasterTiles.push(tile);
    tile.image.pixels = nullptr;
}

void EngineHost::clearRasterTiles()
{
    for (RasterTile& tile : m_rasterTiles)
        releaseTile(tile.image);
    m_rasterTiles.clear();
}

void EngineHost::damageRasterTiles(const PageState& state)
{
    for (RasterTile* job : m_rasterJobs)
        job->dirty.unite(tileDamage(state, job->image));
    for (usize index = m_rasterTiles.size(); state.scene && index > 0; --index) {
        TileImage& tile = m_rasterTiles[index - 1].image;
        if (state.scene->plane(tile.planeId()))
            continue;
        releaseTile(tile);
        m_rasterTiles.remove(index - 1);
    }
    if (!m_compositeLayers && state.documentDamage.full() && state.fixedDamage.full()) {
        clearRasterTiles();
        return;
    }
    for (RasterTile& tile : m_rasterTiles)
        tile.dirty.unite(tileDamage(state, tile.image));
}

void EngineHost::push(HostMessage&& message)
{
    bool wake;
    {
        platform::MutexLocker locker(m_mutex);
        wake = claimWake();
        m_messages.push(move(message));
    }
    if (wake)
        m_listener.hostHasMessages();
}

bool EngineHost::claimWake()
{
    const bool wake = !m_notified;
    m_notified = true;
    return wake;
}

void EngineHost::takeMessages(Vector<HostMessage>& output, bool accept)
{
    platform::MutexLocker locker(m_mutex);
    output = move(m_messages);
    m_messages.clear();
    m_notified = false;
    m_pendingMiniAppEvents = 0;
    if (!m_compositeLayers)
        return;
    for (usize index = 0; index < output.size();) {
        HostMessage& message = output[index];
        if (message.type == MessageType::State) {
            if (!accept && message.state.hasContent && message.state.documentId == m_rasterScene.documentId) {
                m_messages.push(move(message));
                output.remove(index);
                continue;
            }
            acceptScene(message.state);
        }
        ++index;
    }
}

EngineHost::RasterScene EngineHost::rasterScene(const PageState& state)
{
    RasterScene scene;
    if (state.scene) {
        scene.composition = state.scene;
        scene.list = state.scene->list;
        scene.scrollX = state.scene->scrollX;
        scene.scrollY = state.scene->scrollY;
    }
    scene.documentId = state.documentId;
    scene.generation = state.generation;
    scene.traceNavigation = state.traceNavigation;
    scene.canvasColor = state.canvasColor;
    scene.width = state.contentWidth;
    scene.height = state.contentHeight;
    return scene;
}

void EngineHost::acceptScene(const PageState& state)
{
    const bool replaced = state.documentId != m_rasterScene.documentId;
    m_rasterScene = rasterScene(state);
    if (replaced)
        clearRasterTiles();
    damageRasterTiles(state);
}

void EngineHost::publishScene(HostMessage&& message, RasterScene&& scene)
{
    PageState& state = message.state;
    const u64 now = platform::monotonicMilliseconds();
    state.generation = ++m_sceneGeneration;
    if (m_composedDocument != state.documentId) {
        m_composedDocument = state.documentId;
        m_compositor.reset();
    }
    if (scene.list) {
        const float pageScale = state.initialScale > 0 ? state.initialScale : 1;
        const paint::SceneView view { { scene.scrollX, scene.scrollY, m_initialScreen.width / pageScale, m_initialScreen.height / pageScale },
            pageScale * m_initialScreen.pixelRatio };
        state.scene = m_compositor.compose(scene.list, scene.scrollX, scene.scrollY, view, now);
        if (m_compositor.takeWithdrawnAnimations())
            m_activePage->resumeAnimations();
        m_activePage->setAnchorsDetached(state.documentId, m_compositor.anchorsDetached());
        state.touchMap = m_activePage->touchMap(state.documentId);
        state.fixedBounds = state.scene->plane(paint::kFixedPlane)->bounds;
        scheduleSceneExpiry(now);
        if (now >= m_nextSceneReport && !state.scene->layers.isEmpty()) {
            m_nextSceneReport = now + 1000;
            usize covered = 0;
            for (const paint::ScenePlane& plane : state.scene->planes)
                covered += plane.covered;
            const PoolStats raster = memory::stats(Pool::Raster), images = memory::stats(Pool::Image);
            platform::trace::event("composite.scene", state.traceNavigation,
                "layers=%zu planes=%zu covered=%zu raster_kib=%zu raster_peak_kib=%zu image_kib=%zu image_peak_kib=%zu total_kib=%zu total_peak_kib=%zu",
                state.scene->layers.size(), state.scene->planes.size(), covered, raster.current / 1024, raster.peak / 1024,
                images.current / 1024, images.peak / 1024,
                memory::totalCurrent() / 1024, memory::totalPeak() / 1024);
        }
    }
    for (;;) {
        Ref<paint::Scene> accepted;
        u32 generation, documentId, canvasColor;
        {
            platform::MutexLocker locker(m_mutex);
            accepted = m_rasterScene.composition;
            generation = m_rasterScene.generation;
            documentId = m_rasterScene.documentId;
            canvasColor = m_rasterScene.canvasColor;
        }
        state.documentDamage = {};
        state.fixedDamage = {};
        state.planeDamage.clear();
        state.damageBase = 0;
        if (accepted && state.scene && documentId == state.documentId) {
            state.damageBase = generation;
            if (canvasColor != state.canvasColor)
                state.documentDamage.invalidate();
            for (const paint::ScenePlane& plane : state.scene->planes) {
                PlaneDamage entry;
                entry.plane = plane.id;
                state.scene->compare(plane, *accepted, entry.damage);
                platform::trace::event("damage.plane", state.traceNavigation, "plane=%u full=%d width=%.0f height=%.0f", plane.id, entry.damage.full(),
                    static_cast<double>(plane.bounds.width), static_cast<double>(plane.bounds.height));
                if (plane.id == paint::kDocumentPlane)
                    state.documentDamage.merge(entry.damage);
                else if (plane.id == paint::kFixedPlane)
                    state.fixedDamage.merge(entry.damage);
                else
                    state.planeDamage.push(move(entry));
            }
        } else {
            state.documentDamage.invalidate();
            state.fixedDamage.invalidate();
        }
        bool wake;
        {
            platform::MutexLocker locker(m_mutex);
            if (m_rasterScene.generation != generation || m_rasterScene.documentId != documentId)
                continue;
            for (usize index = m_messages.size(); index > 0; --index) {
                if (m_messages[index - 1].type == MessageType::State)
                    m_messages.remove(index - 1);
            }
            m_messages.push(move(message));
            wake = claimWake();
        }
        if (wake)
            m_listener.hostHasMessages();
        return;
    }
}

void EngineHost::scheduleSceneExpiry(u64 now)
{
    m_loop.cancel(m_sceneTimer);
    m_sceneTimer = {};
    const u64 expiry = m_compositor.nextExpiry();
    if (expiry)
        m_sceneTimer = m_loop.schedule(static_cast<u32>(expiry > now ? expiry - now + 1 : 1), &sceneExpired, this);
}

void EngineHost::sceneExpired(void* self)
{
    EngineHost& host = *static_cast<EngineHost*>(self);
    host.m_sceneTimer = {};
    host.publishState();
}

void EngineHost::publishState()
{
    HostMessage message {};
    message.type = MessageType::State;
    PageState& state = message.state;
    const page::Content* content = m_activePage->content();
    bool crossDocLoading = m_activePage->isLoading() && content
        && m_activePage->provisionalUrl().withoutFragment() != content->url().withoutFragment();
    bool staleHomeContent = crossDocLoading
        && content->url().scheme() == StringView("about")
        && (content->url().pathname() == StringView("home") || content->url().pathname() == StringView("matterhorn"));
    const page::Content* visibleContent = staleHomeContent ? nullptr : content;
    state.generation = m_activePage->generation();
    state.finishedPan = m_finishedPan;
    state.documentId = visibleContent ? visibleContent->documentId() : 0;
    state.loading = m_activePage->isLoading();
    state.canGoBack = m_activePage->canGoBack();
    state.canGoForward = m_activePage->canGoForward();
    state.hasContent = visibleContent != nullptr;
    if (state.loading)
        copyText(state.url, m_activePage->provisionalUrl().href());
    else if (visibleContent)
        copyText(state.url, visibleContent->url().href());
    if (visibleContent) {
        state.traceNavigation = visibleContent->traceNavigation();
        const page::ViewportGeometry& geometry = visibleContent->geometry();
        if (!crossDocLoading)
            copyText(state.title, visibleContent->title());
        state.contentWidth = visibleContent->contentWidth();
        state.contentHeight = visibleContent->contentHeight();
        state.layoutWidth = geometry.layoutWidth;
        state.initialScale = geometry.initialScale;
        state.minimumScale = geometry.minimumScale;
        state.maximumScale = geometry.maximumScale;
        state.canvasColor = visibleContent->canvasColor();
    }
    RasterScene scene;
    scene.generation = state.generation;
    if (visibleContent) {
        scene.list = visibleContent->displayList();
        if (m_compositeFixed && scene.list && scene.list->hasFixedForeground())
            state.fixedBounds = scene.list->fixedBounds();
        scene.documentId = state.documentId;
        scene.traceNavigation = state.traceNavigation;
        scene.canvasColor = state.canvasColor;
        scene.width = state.contentWidth;
        scene.height = state.contentHeight;
        scene.scrollX = visibleContent->scrollX();
        scene.scrollY = visibleContent->scrollY();
    }
    if (m_compositeLayers) {
        publishScene(move(message), move(scene));
        return;
    }
    if (m_compositeFixed && scene.list && m_rasterScene.list && scene.documentId == m_rasterScene.documentId) {
        state.damageBase = m_rasterScene.generation;
        if (scene.canvasColor != m_rasterScene.canvasColor
            || (!scene.list->hasFixedForeground() && scene.list->fixedStart() < scene.list->size()
                && (scene.scrollX != m_rasterScene.scrollX || scene.scrollY != m_rasterScene.scrollY)))
            state.documentDamage.invalidate();
        scene.list->comparePlane(*m_rasterScene.list, false, state.documentDamage);
        scene.list->comparePlane(*m_rasterScene.list, true, state.fixedDamage);
    } else {
        state.documentDamage.invalidate();
        state.fixedDamage.invalidate();
    }
    bool wake;
    {
        platform::MutexLocker locker(m_mutex);
        swap(scene, m_rasterScene);
        if (m_compositeFixed)
            damageRasterTiles(state);
        wake = claimWake();
        bool coalesced = false;
        if (message.state.documentId != 0) {
            for (usize i = m_messages.size(); i > 0; --i) {
                HostMessage& prev = m_messages[i - 1];
                if (prev.type == MessageType::State) {
                    if (prev.state.documentId == message.state.documentId && prev.state.loading == message.state.loading) {
                        for (usize index = m_messages.size(); m_compositeFixed && index > i; --index) {
                            HostMessage& queued = m_messages[index - 1];
                            if (queued.type != MessageType::Tile)
                                continue;
                            if (queued.tile.generation == state.damageBase && tileDamage(state, queued.tile).isEmpty()) {
                                queued.tile.generation = state.generation;
                                continue;
                            }
                            releaseTile(queued.tile);
                            m_messages.remove(index - 1);
                        }
                        if (state.damageBase == prev.state.generation) {
                            state.damageBase = prev.state.damageBase;
                            state.documentDamage.merge(prev.state.documentDamage);
                            state.fixedDamage.merge(prev.state.fixedDamage);
                        } else {
                            state.documentDamage.invalidate();
                            state.fixedDamage.invalidate();
                        }
                        prev = move(message);
                        coalesced = true;
                    }
                    break;
                }
            }
        }
        if (!coalesced)
            m_messages.push(move(message));
    }
    if (wake)
        m_listener.hostHasMessages();
}

void EngineHost::pageMiniAppEvent(u32 documentId, StringView name, StringView json)
{
    bool wake;
    {
        platform::MutexLocker locker(m_mutex);
        if (m_closing || m_pendingMiniAppEvents >= 128)
            return;
        HostMessage message {};
        message.type = MessageType::MiniAppEvent;
        message.miniAppDocumentId = documentId;
        copyText(message.miniAppEventName, name);
        copyText(message.miniAppEventData, json);
        wake = claimWake();
        m_messages.push(move(message));
        ++m_pendingMiniAppEvents;
    }
    if (wake)
        m_listener.hostHasMessages();
}

void EngineHost::pageNavigationStarted(const net::Url&)
{
    pageTextInput(page::TextInputState {});
    publishState();
}

void EngineHost::pageFocus(page::Page& page)
{
    if (m_activePage == &page)
        return;
    m_activePage->setVisible(false);
    m_activePage = &page;
    page.setScreen(m_initialScreen);
    page.setVisible(true);
    publishState();
}

void EngineHost::pageContentChanged()
{
    publishState();
}

void EngineHost::pageNavigationFinished(net::NetError)
{
    publishState();
}

void EngineHost::pageScrollRequested(float x, float y)
{
    const auto* content = m_activePage->content();
    if (!content)
        return;
    HostMessage message {};
    message.type = MessageType::Scroll;
    message.scrollDocumentId = content->documentId();
    message.x = x;
    message.y = y;
    push(move(message));
}

bool EngineHost::pagePanStarted(const page::PanGesture& gesture)
{
    const auto* content = m_activePage->content();
    if (!content)
        return false;
    HostMessage message {};
    message.type = MessageType::Pan;
    message.panDocumentId = content->documentId();
    message.pan = gesture;
    push(move(message));
    return true;
}

void EngineHost::pagePanMoved(u64 scroller, float x, float y)
{
    HostMessage message {};
    message.type = MessageType::PanMoved;
    message.panDocumentId = m_activePage->content() ? m_activePage->content()->documentId() : 0;
    message.pan.scroller = scroller;
    message.pan.scrollX = x;
    message.pan.scrollY = y;
    push(move(message));
}

void EngineHost::pageZoomRequested(const page::TouchZoom& zoom)
{
    HostMessage message {};
    message.type = MessageType::Zoom;
    message.zoomDocumentId = m_activePage->content() ? m_activePage->content()->documentId() : 0;
    message.zoom = zoom;
    push(move(message));
}

void EngineHost::pageOpenExternal(const net::Url& url)
{
    HostMessage message {};
    message.type = MessageType::External;
    copyText(message.text, url.href());
    push(move(message));
}

void EngineHost::pageTextInput(page::TextInputState&& state)
{
    HostMessage message {};
    message.type = MessageType::TextInput;
    message.textInput = move(state);
    push(move(message));
}

bool EngineHost::pageDialog(script::DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result)
{
    HostMessage request {};
    request.type = MessageType::Dialog;
    request.dialog = kind;
    copyText(request.text, message);
    copyText(request.defaultText, defaultValue);
    {
        platform::MutexLocker locker(m_mutex);
        if (m_closing)
            return false;
        m_dialogWaiting = true;
        m_dialogAnswered = false;
    }
    push(move(request));
    platform::MutexLocker locker(m_mutex);
    while (!m_dialogAnswered && !m_closing)
        m_dialogCondition.wait(m_mutex);
    m_dialogWaiting = false;
    if (!m_dialogAnswered)
        return false;
    result = move(m_dialogAnswer);
    return m_dialogAccepted;
}

void EngineHost::answerDialog(bool accepted, StringView text)
{
    platform::MutexLocker locker(m_mutex);
    if (!m_dialogWaiting)
        return;
    m_dialogAccepted = accepted;
    copyText(m_dialogAnswer, text);
    m_dialogAnswered = true;
    m_dialogCondition.signal();
}

}
