#include "engine_host.h"

#include "media/media_source.h"
#include "paint/rasterizer.h"
#include "platform/browser_identity.h"
#include "platform/clock.h"
#include "platform/system_memory.h"
#include "platform/trace.h"
#include "script/idb_store.h"

#include <stdio.h>
#include <string.h>

namespace mh::app {

namespace {

constexpr u32 kNoScripts = ~0u;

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
{
    m_network.transport = &m_transport;
    m_active = &addTab(kFirstTab);
}

void EngineHost::setRequestFilter(net::RequestFilter* filter)
{
    MH_CHECK(!m_running);
    m_network.filter = filter;
}

void EngineHost::setOffersDownloads(bool offers)
{
    MH_CHECK(!m_running);
    m_offersDownloads = offers;
}

void EngineHost::setSupportsFullscreen(bool supports)
{
    MH_CHECK(!m_running);
    m_supportsFullscreen = supports;
}

EngineHost::~EngineHost()
{
    shutdown();
    m_active = nullptr;
    while (!m_tabs.isEmpty())
        destroyTab(*m_tabs.last());
    releaseForgottenTabs(this);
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
    m_screen = screen;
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
    platform::holdPriority(platform::SteadyPriority::Script);
    const bool monitored = platform::trace::startMonitor();
#if MH_HAS_CPU_SAMPLER
    platform::CpuSampler sampler;
    if (monitored)
        sampler.startForCurrentThread();
#endif
    memory::ThreadCache memoryCache;
    memoryCache.bindToThread();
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
        host.m_cookies.setChangeHandler(&cookiesChanged, &host);
        host.storagePath("hsts", path, sizeof(path));
        host.m_hsts.load(path, now);
        host.storagePath("permissions", path, sizeof(path));
        host.m_permissions.open(path);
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
        if (host.m_active)
            host.m_active->page->setScreen(host.m_screen);
    }
    host.m_loop.setRefreshSource(&refreshWanted, &host);
    if (host.m_scripts.raw()) {
        host.m_releaseCommand = host.createCommand(CommandType::ReleasePage);
        host.m_memoryGuard.start();
    }
    host.m_loop.run();
    host.m_memoryGuard.stop();
    if (Command* const command = __atomic_exchange_n(&host.m_releaseCommand, static_cast<Command*>(nullptr), __ATOMIC_ACQ_REL)) {
        destroyAt(command);
        memory::deallocate(Pool::Base, command, sizeof(Command));
    }
    host.cancelImageFetch();
    host.releaseIconFetches(false);
    host.removeDownloads(false);
    host.m_offers.clear();
    for (Tab* tab : host.m_tabs)
        tab->page->stop();
    host.m_transport.stop();
    host.m_cookies.setChangeHandler(nullptr, nullptr);
    host.saveNetworkState();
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

void EngineHost::postRelief(CommandType type, bool complete)
{
    void* const storage = memory::tryAllocate(Pool::Base, sizeof(Command));
    if (!storage)
        return;
    Command* command = constructAt<Command>(storage);
    command->host = this;
    command->type = type;
    command->complete = complete;
    post(command);
}

void EngineHost::post(Command* command)
{
    if (command->type == CommandType::Device && command->device.type == device::Report::Type::Sensors) {
        {
            platform::MutexLocker locker(m_mutex);
            if (!m_pendingSensors) {
                m_pendingSensors = command;
                m_loop.post(&runCommand, command);
                return;
            }
            command->device.sensors.addMissing(m_pendingSensors->device.sensors);
            m_pendingSensors->device = move(command->device);
        }
        destroyAt(command);
        memory::deallocate(Pool::Base, command, sizeof(Command));
        return;
    }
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
            m_pendingScroll->scrollRequest = command->scrollRequest;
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
    command->interruption = type == CommandType::Quit ? m_scripts.requestInterruption() : requestInterruption();
    post(command);
}

u32 EngineHost::requestInterruption(u32 tab)
{
    u32 session = kNoScripts;
    {
        platform::MutexLocker locker(m_mutex);
        const u32 target = tab ? tab : m_targetTab;
        for (const TabScripts& scripts : m_tabScripts) {
            if (scripts.tab == target)
                session = scripts.session;
        }
    }
    return m_scripts.requestInterruption(session);
}

void EngineHost::rememberScripts(const Tab& tab)
{
    platform::MutexLocker locker(m_mutex);
    m_tabScripts.push({ tab.id, tab.page->session() });
}

void EngineHost::runCommand(void* opaque)
{
    Command* command = static_cast<Command*>(opaque);
    EngineHost& host = *command->host;
    if (command->type == CommandType::Scroll || command->type == CommandType::Device
        || (command->type == CommandType::Touch && command->touchPhase == page::TouchPhase::Move)) {
        platform::MutexLocker locker(host.m_mutex);
        if (host.m_pendingScroll == command)
            host.m_pendingScroll = nullptr;
        if (host.m_pendingSensors == command)
            host.m_pendingSensors = nullptr;
        if (host.m_pendingTouchMove == command)
            host.m_pendingTouchMove = nullptr;
    }
    host.execute(*command);
    destroyAt(command);
    memory::deallocate(Pool::Base, command, sizeof(Command));
}

void EngineHost::loadInput(StringView input, u32 tab)
{
    Command* command = createCommand(CommandType::LoadInput);
    copyText(command->text, input);
    command->tab = tab;
    command->interruption = requestInterruption(tab);
    post(command);
}

void EngineHost::launchMiniApp(StringView url)
{
    Command* command = createCommand(CommandType::LaunchMiniApp);
    copyText(command->text, url);
    command->interruption = requestInterruption();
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
    m_memoryGuard.setWatching(false);
    post(createCommand(CommandType::Suspend));
}

void EngineHost::resume()
{
    m_memoryGuard.setWatching(true);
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

void EngineHost::acceptScroll(u32 request)
{
    m_acceptedScroll = request;
}

void EngineHost::setScrollPosition(float x, float y, u32 documentId, u64 scroller)
{
    Command* command = createCommand(CommandType::Scroll);
    command->scrollRequest = m_acceptedScroll;
    command->scroller = scroller;
    command->documentId = documentId;
    command->x = x;
    command->y = y;
    post(command);
}

void EngineHost::setVisualViewport(float scale, float width, float height, u32 documentId)
{
    Command* command = createCommand(CommandType::VisualViewport);
    command->documentId = documentId;
    command->scale = scale;
    command->x = width;
    command->y = height;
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

void EngineHost::editTextInput(u32 documentId, page::TextInputEdit edit, StringView previous, StringView value)
{
    const StringView text = page::describeTextInput(previous, value, edit);
    Command* command = createCommand(CommandType::TextInput);
    command->documentId = documentId;
    command->edit = edit;
    copyText(command->text, text);
    post(command);
}

void EngineHost::finishChoices(u32 documentId, u32 frame, u32 session, bool accepted, StringView chosen)
{
    Command* command = createCommand(CommandType::FinishChoices);
    command->documentId = documentId;
    command->frame = frame;
    command->session = session;
    command->submit = accepted;
    copyText(command->text, chosen);
    post(command);
}

void EngineHost::finishFiles(u32 documentId, u32 frame, u32 session, Vector<page::ChosenFile>&& files)
{
    Command* command = createCommand(CommandType::FinishFiles);
    command->documentId = documentId;
    command->frame = frame;
    command->session = session;
    command->files = move(files);
    post(command);
}

void EngineHost::persist()
{
    post(createCommand(CommandType::Persist));
}

u32 EngineHost::openTab(bool isPrivate)
{
    Command* command = createCommand(CommandType::OpenTab);
    command->isPrivate = isPrivate;
    const u32 tab = __atomic_add_fetch(&m_lastTab, 1u, __ATOMIC_RELAXED);
    command->tab = tab;
    post(command);
    return tab;
}

void EngineHost::restoreTab(u32 tab, Vector<page::HistoryEntry>&& history, usize index)
{
    Command* command = createCommand(CommandType::RestoreTab);
    command->tab = tab;
    command->history = move(history);
    command->historyIndex = index;
    post(command);
}

void EngineHost::endPrivateBrowsing()
{
    post(createCommand(CommandType::EndPrivateBrowsing));
}

u32 EngineHost::findText(StringView text, bool forward)
{
    const u32 request = ++m_postedFind;
    Command* command = createCommand(CommandType::Find);
    copyText(command->text, text);
    command->forward = forward;
    command->findRequest = request;
    post(command);
    return request;
}

void EngineHost::resetFind()
{
    post(createCommand(CommandType::ResetFind));
}

u32 EngineHost::findArticle()
{
    const u32 request = ++m_postedArticle;
    Command* command = createCommand(CommandType::FindArticle);
    command->articleRequest = request;
    post(command);
    return request;
}

void EngineHost::showReader(const page::ReaderStyle& style)
{
    Command* command = createCommand(CommandType::ShowReader);
    command->readerStyle = style;
    post(command);
}

void EngineHost::hideReader()
{
    post(createCommand(CommandType::HideReader));
}

u32 EngineHost::selectTab(u32 tab)
{
    u32 activation;
    {
        platform::MutexLocker locker(m_mutex);
        activation = ++m_postedActivation;
        m_targetTab = tab;
    }
    Command* command = createCommand(CommandType::SelectTab);
    command->interruption = m_scripts.requestInterruption(kNoScripts);
    command->tab = tab;
    command->activation = activation;
    post(command);
    return activation;
}

u32 EngineHost::closeTab(u32 tab, u32 successor)
{
    Command* command = createCommand(CommandType::CloseTab);
    command->tab = tab;
    command->successor = successor;
    command->interruption = requestInterruption(tab);
    u32 activation;
    {
        platform::MutexLocker locker(m_mutex);
        if (successor) {
            command->activation = ++m_postedActivation;
            m_targetTab = successor;
        }
        activation = m_postedActivation;
    }
    post(command);
    return activation;
}

void EngineHost::clearSiteData()
{
    post(createCommand(CommandType::ClearSiteData));
}

u32 EngineHost::requestTarget(float x, float y, u32 documentId)
{
    const u32 request = ++m_postedTarget;
    Command* command = createCommand(CommandType::Target);
    command->x = x;
    command->y = y;
    command->documentId = documentId;
    command->targetRequest = request;
    post(command);
    return request;
}

void EngineHost::clearSelection()
{
    post(createCommand(CommandType::ClearSelection));
}

void EngineHost::fetchImage(StringView url)
{
    Command* command = createCommand(CommandType::FetchImage);
    copyText(command->text, url);
    post(command);
}

void EngineHost::fetchIcon(u32 tab)
{
    Command* command = createCommand(CommandType::FetchIcon);
    command->tab = tab;
    post(command);
}

u32 EngineHost::startDownload(StringView url, StringView referrer, const char* path, u32 tab)
{
    const u32 id = __atomic_add_fetch(&m_lastDownload, 1u, __ATOMIC_RELAXED);
    Command* command = createCommand(CommandType::StartDownload);
    command->download = id;
    command->tab = tab;
    copyText(command->text, url);
    copyText(command->referrer, referrer);
    copyText(command->path, StringView::fromCString(path));
    command->path.push('\0');
    post(command);
    return id;
}

void EngineHost::acceptDownload(u32 id, const char* path)
{
    Command* command = createCommand(CommandType::AcceptDownload);
    command->download = id;
    copyText(command->path, StringView::fromCString(path));
    command->path.push('\0');
    post(command);
}

void EngineHost::reportDevice(device::Report&& report)
{
    Command* command = createCommand(CommandType::Device);
    command->device = move(report);
    post(command);
}

void EngineHost::setPermission(StringView origin, device::FeatureMask features, device::PermissionState state)
{
    Command* command = createCommand(CommandType::Permission);
    command->text.append(origin.data(), origin.length());
    command->features = features;
    command->permission = state;
    post(command);
}

void EngineHost::deviceRequest(device::Request&& request)
{
    HostMessage message {};
    message.type = MessageType::Device;
    message.device = move(request);
    push(move(message));
}

void EngineHost::cancelDownload(u32 id)
{
    Command* command = createCommand(CommandType::CancelDownload);
    command->download = id;
    post(command);
}

void EngineHost::downloadChanged(FileDownload& download)
{
    HostMessage message {};
    message.type = MessageType::Download;
    message.download = download.state();
    push(move(message));
}

void EngineHost::offerDownload(const Tab& tab, bool desktop, page::DownloadRequest&& request)
{
    const u32 id = __atomic_add_fetch(&m_lastDownload, 1u, __ATOMIC_RELAXED);
    HostMessage message {};
    message.type = MessageType::DownloadRequested;
    message.tab = tab.id;
    message.download.id = id;
    message.download.total = request.size > 0 ? static_cast<u64>(request.size) : 0;
    downloadName(StringView(request.disposition.data(), request.disposition.size()), StringView(request.name.data(), request.name.size()), request.request.url, message.download.name);
    copyText(message.text, request.request.url.href());
    if (request.request.referrer.isValid())
        copyText(message.defaultText, request.request.referrer.href());
    const StringView scheme = request.request.url.scheme();
    message.repeatable = !tab.session && !request.request.post && (scheme == "http" || scheme == "https");
    m_offers.push(DownloadOffer { id, move(request), tab.session, desktop });
    push(move(message));
}

void EngineHost::beginDownload(u32 id, const char* path)
{
    removeDownloads(true);
    for (DownloadOffer& offer : m_offers) {
        if (offer.id != id)
            continue;
        auto* download = constructAt<FileDownload>(memory::allocate(Pool::Network, sizeof(FileDownload)), networkOf(offer.session), static_cast<DownloadListener&>(*this), id);
        m_downloads.push(download);
        download->start(offer.request, offer.desktop ? platform::desktopCompatibilityUserAgent() : StringView(), path);
        return;
    }
    HostMessage message {};
    message.type = MessageType::Download;
    message.download.id = id;
    message.download.finished = true;
    message.download.failed = true;
    push(move(message));
}

void EngineHost::removeOffer(u32 id)
{
    for (usize index = 0; index < m_offers.size(); ++index) {
        if (m_offers[index].id == id) {
            m_offers.remove(index);
            return;
        }
    }
}

void EngineHost::fetchImage(const Command& command)
{
    cancelImageFetch();
    m_imageFetch = constructAt<ImageFetch>(memory::allocate(Pool::Network, sizeof(ImageFetch)), *this, m_active ? m_active->session : Ref<PrivateSession>());
    m_imageFetch->start(StringView(command.text.data(), command.text.size()),
        m_active && m_active->page->content() ? &m_active->page->content()->url() : nullptr);
}

void EngineHost::cancelImageFetch()
{
    if (!m_imageFetch)
        return;
    destroyAt(m_imageFetch);
    memory::deallocate(Pool::Network, m_imageFetch, sizeof(ImageFetch));
    m_imageFetch = nullptr;
}

void EngineHost::fetchIcon(const Command& command)
{
    releaseIconFetches(true);
    Tab* tab = findTab(command.tab);
    if (!tab || tab->session || !tab->page->content())
        return;
    IconFetch* fetch = constructAt<IconFetch>(memory::allocate(Pool::Network, sizeof(IconFetch)), *this, *tab->page->content());
    m_iconFetches.push(fetch);
    fetch->startNext();
}

void EngineHost::releaseIconFetches(bool finishedOnly)
{
    Vector<IconFetch*> kept;
    for (IconFetch* fetch : m_iconFetches) {
        if (finishedOnly && !fetch->isFinished()) {
            kept.push(fetch);
            continue;
        }
        destroyAt(fetch);
        memory::deallocate(Pool::Network, fetch, sizeof(IconFetch));
    }
    m_iconFetches = move(kept);
}

void EngineHost::sendFound(const Command& command)
{
    HostMessage message {};
    message.type = MessageType::Found;
    message.findRequest = command.findRequest;
    if (m_active) {
        message.found = m_active->page->findText(StringView(command.text.data(), command.text.size()), command.forward);
        message.scrollDocumentId = m_active->page->content() ? m_active->page->content()->documentId() : 0;
    }
    push(move(message));
}

void EngineHost::refreshWanted(void* opaque)
{
    static_cast<EngineHost*>(opaque)->m_listener.hostWantsRefresh();
}

void EngineHost::removeDownloads(bool finishedOnly)
{
    Vector<FileDownload*> kept;
    for (FileDownload* download : m_downloads) {
        if (finishedOnly && !download->isFinished()) {
            kept.push(download);
            continue;
        }
        const u32 id = download->id();
        const bool saved = download->isFinished() && !download->state().failed;
        destroyAt(download);
        memory::deallocate(Pool::Network, download, sizeof(FileDownload));
        if (saved)
            removeOffer(id);
    }
    m_downloads = move(kept);
}

void EngineHost::execute(Command& command)
{
    m_scripts.clearInterruption(command.interruption);
    switch (command.type) {
    case CommandType::DialogKey:
    case CommandType::TextInput:
    case CommandType::FinishChoices:
    case CommandType::FinishFiles:
    case CommandType::LaunchMiniApp:
    case CommandType::SendMiniAppEvent:
    case CommandType::Back:
    case CommandType::Forward:
    case CommandType::Reload:
    case CommandType::Stop:
    case CommandType::Tap:
    case CommandType::Touch:
    case CommandType::Scroll:
    case CommandType::VisualViewport:
    case CommandType::StartPan:
        if (m_active)
            executeOnPage(*m_active->page, command);
        break;
    case CommandType::LoadInput:
        if (Tab* tab = command.tab ? findTab(command.tab) : m_active)
            tab->page->loadInput(StringView(command.text.data(), command.text.size()));
        break;
    case CommandType::Reset:
        if (m_active) {
            m_active->page->reset();
            m_active->error = net::NetError::None;
            m_active->navigating = false;
        }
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
        m_screen = command.screen;
        if (m_active)
            m_active->page->setScreen(command.screen);
        break;
    case CommandType::Visibility:
        m_visible = command.visible;
        if (m_active)
            m_active->page->setVisible(command.visible);
        if (!command.visible)
            script::flushWebStorage(m_dataDirectory);
        break;
    case CommandType::Suspend:
        waitForResume();
        break;
    case CommandType::FinishPan:
        m_finishedPan = command.pan;
        if (m_active)
            executeOnPage(*m_active->page, command);
        break;
    case CommandType::OpenTab: {
        page::Page& page = *addTab(command.tab, command.isPrivate).page;
        page.setVisible(false);
        page.setScreen(m_screen);
        break;
    }
    case CommandType::RestoreTab:
        if (Tab* tab = findTab(command.tab))
            tab->page->restoreHistory(command.history, command.historyIndex);
        break;
    case CommandType::SelectTab:
        m_activation = command.activation;
        if (Tab* tab = findTab(command.tab))
            activateTab(tab);
        break;
    case CommandType::CloseTab:
        if (command.activation)
            m_activation = command.activation;
        if (Tab* successor = findTab(command.successor))
            activateTab(successor);
        if (Tab* tab = findTab(command.tab))
            destroyTab(*tab);
        break;
    case CommandType::ClearSiteData:
        if (!m_scripts.clearSiteData())
            platform::trace::event("host.clear_site_data_failed", platform::trace::navigation());
        m_cookies.clear();
        m_hsts.clear();
        m_cache.clear();
        m_bytecodeCache.clear();
        if (m_privateSession) {
            m_privateSession->cookies.clear();
            m_privateSession->hsts.clear();
            m_privateSession->cache.clear();
            m_devices.clearPermissions(m_privateSession->permissions);
        }
        m_devices.clearPermissions(m_permissions);
        saveNetworkState();
        break;
    case CommandType::StartDownload: {
        DownloadOffer offer;
        offer.id = command.download;
        if (const Tab* tab = findTab(command.tab)) {
            offer.session = tab->session;
            offer.desktop = tab->page->isDesktopMode();
        }
        page::NavigationRequest& request = offer.request.request;
        if (net::Url::parse(StringView(command.text.data(), command.text.size()), nullptr, request.url)) {
            const StringView referrer(command.referrer.data(), command.referrer.size());
            if (net::Url::parse(referrer, nullptr, request.referrer))
                net::Url::parse(referrer, nullptr, request.initiator);
            m_offers.push(move(offer));
        }
        beginDownload(command.download, command.path.data());
        break;
    }
    case CommandType::AcceptDownload:
        beginDownload(command.download, command.path.data());
        break;
    case CommandType::CancelDownload:
        for (FileDownload* download : m_downloads) {
            if (download->id() == command.download && !download->isFinished())
                download->cancel();
        }
        removeDownloads(true);
        removeOffer(command.download);
        break;
    case CommandType::EndPrivateBrowsing:
        m_privateSession = {};
        break;
    case CommandType::Find:
        sendFound(command);
        break;
    case CommandType::ResetFind:
        if (m_active)
            m_active->page->resetFind();
        break;
    case CommandType::FindArticle: {
        HostMessage message {};
        message.type = MessageType::Article;
        message.articleRequest = command.articleRequest;
        message.hasArticle = m_active && m_active->page->hasArticle();
        push(move(message));
        break;
    }
    case CommandType::ShowReader:
        if (m_active)
            m_active->page->showReader(command.readerStyle);
        break;
    case CommandType::HideReader:
        if (m_active)
            m_active->page->hideReader();
        break;
    case CommandType::ClearSelection:
        if (m_active)
            m_active->page->clearSelection();
        break;
    case CommandType::FetchImage:
        fetchImage(command);
        break;
    case CommandType::FetchIcon:
        fetchIcon(command);
        break;
    case CommandType::Target:
        sendTarget(m_active ? m_active->page : nullptr, command);
        break;
    case CommandType::Purge:
        if (command.complete) {
            for (Tab* tab : m_tabs)
                tab->page->purgeSvgCache();
            m_scripts.collectGarbage();
            m_transport.closeConnections();
            m_fonts.purge();
        }
        purgeRasterTiles();
        if (!m_cache.isOnDisk())
            m_cache.trim(m_cache.size() / 2);
        if (m_privateSession)
            m_privateSession->cache.trim(m_privateSession->cache.size() / 2);
        if (!m_bytecodeCache.isOnDisk())
            m_bytecodeCache.trim(m_bytecodeCache.size() / 2);
        if (m_compositeLayers) {
            m_compositor.reduceMemory(platform::monotonicMilliseconds());
            publishState();
        }
        if (auto* memoryCache = memory::ThreadCache::current())
            memoryCache->trim();
        break;
    case CommandType::RestMedia:
        if (m_active)
            m_active->page->restPausedMedia();
        break;
    case CommandType::ReleasePage:
        if (m_active)
            m_active->page->releaseForMemory(command.complete ? "little system memory" : "failed allocation");
        platform::setAwaitsRelease(false);
        __atomic_store_n(&m_releaseCommand, createCommand(CommandType::ReleasePage), __ATOMIC_RELEASE);
        m_memoryGuard.pageReleased();
        break;
    case CommandType::Persist:
        for (Tab* tab : m_tabs)
            reportTab(*tab);
        saveNetworkState();
        script::flushWebStorage(m_dataDirectory);
        break;
    case CommandType::Device:
        m_devices.report(command.device);
        break;
    case CommandType::Permission:
        m_devices.setPermission(m_permissions, StringView(command.text.data(), command.text.size()), command.features, command.permission);
        break;
    case CommandType::Quit:
        m_loop.stop();
        break;
    }
}

void EngineHost::executeOnPage(page::Page& page, Command& command)
{
    const StringView text(command.text.data(), command.text.size());
    const bool shown = page.content() && page.content()->documentId() == command.documentId;
    switch (command.type) {
    case CommandType::DialogKey:
        if (shown || !command.documentId)
            page.dialogKey(text);
        break;
    case CommandType::FinishChoices:
        page.finishChoices(command.documentId, command.frame, command.session, command.submit, text);
        break;
    case CommandType::FinishFiles:
        page.finishFiles(command.documentId, command.frame, command.session, command.files);
        break;
    case CommandType::TextInput:
        page.editTextInput(command.documentId, command.edit, text);
        break;
    case CommandType::LaunchMiniApp:
        page.launchMiniApp(text);
        break;
    case CommandType::SendMiniAppEvent:
        page.sendMiniAppEvent(command.documentId, StringView(command.miniAppEventName.data(), command.miniAppEventName.size()), text);
        break;
    case CommandType::Back:
        page.goBack();
        break;
    case CommandType::Forward:
        page.goForward();
        break;
    case CommandType::Reload:
        page.reload();
        break;
    case CommandType::Stop:
        page.stop();
        publishState();
        break;
    case CommandType::Tap:
        if (shown || !command.documentId)
            page.activate(command.x, command.y);
        break;
    case CommandType::Touch:
        page.touch(command.touchPhase, command.contacts.data(), command.contacts.size(), command.documentId);
        break;
    case CommandType::Scroll:
        if (!shown && command.documentId)
            break;
        if (command.scroller)
            page.scrollPannedElement(command.scroller, command.x, command.y);
        else if (!command.documentId || !m_active || command.scrollRequest >= m_active->scrollRequest)
            page.setScrollPosition(command.x, command.y);
        break;
    case CommandType::VisualViewport:
        if (shown)
            page.setVisualViewport(command.scale, command.x, command.y);
        break;
    case CommandType::StartPan:
        page.startPan(command.documentId, command.contact, command.scroller, command.horizontal);
        break;
    case CommandType::FinishPan:
        if (shown)
            page.finishPan();
        break;
    default:
        break;
    }
}

void EngineHost::sendTarget(page::Page* page, const Command& command)
{
    HostMessage message {};
    message.type = MessageType::Target;
    message.targetRequest = command.targetRequest;
    if (page && page->content() && page->content()->documentId() == command.documentId) {
        page->targetAt(command.x, command.y, message.target);
        if (!message.target.link.isValid() && !message.target.image.isValid() && page->selectTextAt(command.x, command.y))
            page->selectedText(message.text);
    }
    push(move(message));
}

void EngineHost::ImageFetch::start(StringView address, const net::Url* page)
{
    m_headers.add("Accept", "image/png,image/jpeg,image/gif");
    net::Url url;
    net::LoadOptions options;
    options.destination = net::RequestDestination::Image;
    options.headers = &m_headers;
    options.initiator = page;
    options.referrer = page;
    options.siteForCookies = page;
    if (!net::Url::parse(address, nullptr, url) || !m_loader.start(url, options))
        finish();
}

void EngineHost::ImageFetch::onResourceResponse(const net::Url&, u16 status, const net::HeaderList&)
{
    if (status < 400)
        return;
    m_loader.cancel();
    finish();
}

void EngineHost::ImageFetch::onResourceData(const u8* data, usize length)
{
    if (m_data.size() + length <= kMaximumSize) {
        m_data.append(data, length);
        return;
    }
    m_loader.cancel();
    m_data.clear();
    finish();
}

void EngineHost::ImageFetch::onResourceFinished(net::NetError error)
{
    if (error != net::NetError::None)
        m_data.clear();
    finish();
}

void EngineHost::ImageFetch::finish()
{
    HostMessage message {};
    message.type = MessageType::Image;
    message.image = move(m_data);
    m_host.push(move(message));
}

EngineHost::IconFetch::IconFetch(EngineHost& host, const page::Content& content)
    : m_host(host)
    , m_loader(host.m_network, *this)
{
    m_page = content.url().clone();
    content.collectIcons(m_addresses);
    m_headers.add("Accept", "image/png,image/jpeg,image/gif,image/x-icon,image/*;q=0.8");
}

EngineHost::IconFetch::~IconFetch()
{
    m_host.m_loop.cancel(m_continuation);
}

void EngineHost::IconFetch::startNext()
{
    net::LoadOptions options;
    options.destination = net::RequestDestination::Image;
    options.headers = &m_headers;
    options.initiator = &m_page;
    options.referrer = &m_page;
    options.siteForCookies = &m_page;
    while (m_attempt < m_addresses.size() && m_attempt < kMaximumAttempts) {
        m_data.clear();
        if (m_loader.start(m_addresses[m_attempt++], options))
            return;
    }
    m_data.clear();
    m_finished = true;
}

void EngineHost::IconFetch::continueFetch(void* opaque)
{
    IconFetch& fetch = *static_cast<IconFetch*>(opaque);
    fetch.m_continuation = net::TimerId();
    fetch.startNext();
}

void EngineHost::IconFetch::abandon()
{
    m_continuation = m_host.m_loop.schedule(0, &continueFetch, this);
}

bool EngineHost::IconFetch::holdsImage() const
{
    static constexpr u8 kIconSignature[] = { 0, 0, 1, 0 };
    const image::ImageFormat format = image::sniffImageFormat(m_data.data(), m_data.size());
    return (format != image::ImageFormat::Unknown && format != image::ImageFormat::Svg)
        || (m_data.size() > sizeof(kIconSignature) && !memcmp(m_data.data(), kIconSignature, sizeof(kIconSignature)));
}

void EngineHost::IconFetch::onResourceResponse(const net::Url&, u16 status, const net::HeaderList&)
{
    if (status < 400)
        return;
    m_loader.cancel();
    abandon();
}

void EngineHost::IconFetch::onResourceData(const u8* data, usize length)
{
    if (m_data.size() + length <= kMaximumSize) {
        m_data.append(data, length);
        return;
    }
    m_loader.cancel();
    abandon();
}

void EngineHost::IconFetch::onResourceFinished(net::NetError error)
{
    if (error != net::NetError::None || !holdsImage()) {
        abandon();
        return;
    }
    HostMessage message {};
    message.type = MessageType::Icon;
    copyText(message.text, m_page.href());
    message.image = move(m_data);
    m_finished = true;
    m_host.push(move(message));
}

void EngineHost::cookiesChanged(void* self)
{
    EngineHost& host = *static_cast<EngineHost*>(self);
    if (!host.m_cookieTimer.isValid())
        host.m_cookieTimer = host.m_loop.schedule(kCookieSaveDelay, &saveCookies, self);
}

void EngineHost::saveCookies(void* self)
{
    EngineHost& host = *static_cast<EngineHost*>(self);
    host.m_cookieTimer = {};
    char path[600];
    host.storagePath("cookies", path, sizeof(path));
    host.m_cookies.save(path, platform::wallClockSeconds());
}

void EngineHost::saveNetworkState()
{
    const i64 now = platform::wallClockSeconds();
    char path[600];
    storagePath("cookies", path, sizeof(path));
    m_cookies.save(path, now);
    storagePath("hsts", path, sizeof(path));
    m_hsts.save(path, now);
    m_cache.flush();
    m_bytecodeCache.flush();
}

EngineHost::PrivateSession::PrivateSession(EngineHost& host)
    : cache(host.m_loop)
    , network { host.m_loop, host.m_resolver, host.m_tls, host.m_transport.connections(), host.m_network.userAgent, host.m_network.acceptLanguage, &cookies, &hsts, &cache }
    , storage(script::PrivateStorage::create())
{
    network.transport = &host.m_transport;
    network.filter = host.m_network.filter;
    cache.openInMemory(kPrivateCacheCapacity);
}

void EngineHost::PrivateSession::destroy(PrivateSession* session)
{
    destroyAt(session);
    memory::deallocate(Pool::Network, session, sizeof(PrivateSession));
}

EngineHost::Tab& EngineHost::addTab(u32 id, bool isPrivate)
{
    Tab* tab = constructAt<Tab>(memory::allocate(Pool::Base, sizeof(Tab)), *this, id);
    if (isPrivate) {
        if (!m_privateSession)
            m_privateSession = Ref<PrivateSession>::adopt(constructAt<PrivateSession>(memory::allocate(Pool::Network, sizeof(PrivateSession)), *this));
        tab->session = m_privateSession;
    }
    tab->page = constructAt<page::Page>(memory::allocate(Pool::Base, sizeof(page::Page)), networkOf(tab->session), m_fonts, *tab, &m_scripts, m_compositeFixed);
    if (isPrivate)
        tab->page->setPrivateStorage(tab->session->storage);
    m_tabs.push(tab);
    rememberScripts(*tab);
    return *tab;
}

EngineHost::Tab* EngineHost::findTab(u32 id) const
{
    for (Tab* tab : m_tabs) {
        if (tab->id == id)
            return tab;
    }
    return nullptr;
}

void EngineHost::activateTab(Tab* tab)
{
    if (m_active != tab) {
        if (Tab* previous = m_active) {
            reportTab(*previous);
            previous->pageTextInput(page::TextInputState {});
            previous->page->setVisible(false);
        }
        m_active = tab;
        if (tab) {
            {
                platform::MutexLocker locker(m_mutex);
                if (m_activation == m_postedActivation)
                    m_targetTab = tab->id;
            }
            tab->page->setFrozen(false);
            tab->page->setScreen(m_screen);
            tab->page->setVisible(m_visible);
        }
        scheduleFreezing();
    }
    if (tab) {
        HostMessage message {};
        message.type = MessageType::TabActivated;
        message.tab = tab->id;
        message.activation = m_activation;
        push(move(message));
    }
    publishState();
}

void EngineHost::destroyTab(Tab& tab)
{
    if (tab.isActive())
        activateTab(nullptr);
    page::Page* page = tab.page;
    if (tab.scriptOpened) {
        page::Page::destroyWindow(*page);
        return;
    }
    tab.page = nullptr;
    page->keepWindows();
    destroyAt(page);
    memory::deallocate(Pool::Base, page, sizeof(page::Page));
    forgetTab(tab);
}

void EngineHost::forgetTab(Tab& tab)
{
    tab.page = nullptr;
    for (usize index = 0; index < m_tabs.size(); ++index) {
        if (m_tabs[index] == &tab) {
            m_tabs.remove(index);
            break;
        }
    }
    {
        platform::MutexLocker locker(m_mutex);
        for (usize index = 0; index < m_tabScripts.size(); ++index) {
            if (m_tabScripts[index].tab == tab.id) {
                m_tabScripts.remove(index);
                break;
            }
        }
    }
    if (tab.isActive()) {
        m_active = nullptr;
        publishState();
    }
    HostMessage message {};
    message.type = MessageType::TabClosed;
    message.tab = tab.id;
    push(move(message));
    m_forgottenTabs.push(&tab);
    m_loop.post(&releaseForgottenTabs, this);
    if (tab.opener)
        scheduleFreezing();
}

void EngineHost::releaseForgottenTabs(void* self)
{
    EngineHost& host = *static_cast<EngineHost*>(self);
    for (Tab* tab : host.m_forgottenTabs) {
        destroyAt(tab);
        memory::deallocate(Pool::Base, tab, sizeof(Tab));
    }
    host.m_forgottenTabs.clear();
}

void EngineHost::scheduleFreezing()
{
    if (!m_freezeTimer.isValid())
        m_freezeTimer = m_loop.schedule(kFreezeDelay, &freezeBackgroundTabs, this);
}

bool EngineHost::hasOpenedWindow(const Tab& tab) const
{
    for (const Tab* candidate : m_tabs) {
        if (candidate->opener == tab.id)
            return true;
    }
    return false;
}

void EngineHost::freezeBackgroundTabs(void* self)
{
    EngineHost& host = *static_cast<EngineHost*>(self);
    host.m_freezeTimer = {};
    for (Tab* tab : host.m_tabs) {
        if (!tab->isActive() && !tab->page->isLoading() && !host.hasOpenedWindow(*tab))
            tab->page->setFrozen(true);
    }
}

void EngineHost::reportTab(Tab& tab)
{
    HostMessage message {};
    message.type = MessageType::TabUpdated;
    message.tab = tab.id;
    message.loading = tab.page->isLoading() || tab.navigating;
    message.error = tab.error;
    if (tab.page->isLoading())
        copyText(message.text, tab.page->provisionalUrl().href());
    else
        tab.page->copyHistory(message.history, message.historyIndex);
    push(move(message));
}

void EngineHost::reportTabIfChanged(Tab& tab)
{
    const page::Page& page = *tab.page;
    const page::Content* content = page.content();
    const bool loading = page.isLoading() || tab.navigating;
    const StringView url = page.isLoading() ? page.provisionalUrl().href() : content ? content->url().href() : StringView();
    const StringView title = content ? content->title() : StringView();
    if (url == StringView(tab.reportedUrl.data(), tab.reportedUrl.size()) && title == StringView(tab.reportedTitle.data(), tab.reportedTitle.size())
        && loading == tab.reportedLoading && tab.error == tab.reportedError && page.canGoBack() == tab.reportedBack && page.canGoForward() == tab.reportedForward)
        return;
    copyText(tab.reportedUrl, url);
    copyText(tab.reportedTitle, title);
    tab.reportedLoading = loading;
    tab.reportedError = tab.error;
    tab.reportedBack = page.canGoBack();
    tab.reportedForward = page.canGoForward();
    reportTab(tab);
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
    platform::holdPriority(platform::SteadyPriority::Raster);
    memory::ThreadCache memoryCache;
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
            memoryCache.trim();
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

void EngineHost::reclaimClosedPage()
{
    platform::SystemMemory memory;
    if (!platform::readSystemMemory(memory) || memory.available >= memory.total / 5 * 2)
        return;
    platform::trace::event("memory.page_change", platform::trace::navigation(), "used_kib=%llu available_kib=%llu",
        static_cast<unsigned long long>(memory.used >> 10), static_cast<unsigned long long>(memory.available >> 10));
    if (m_tabs.size() > 1)
        relieveMemory(MemoryRelief::Tabs, true);
    for (Tab* tab : m_tabs)
        tab->page->purgeSvgCache();
    m_scripts.collectGarbage();
    if (auto* cache = memory::ThreadCache::current())
        cache->trim();
}

void EngineHost::purgeRasterTiles()
{
    platform::MutexLocker locker(m_mutex);
    ++m_rasterPurgeEpoch;
    clearRasterTiles();
    m_rasterWake.broadcast();
}

void EngineHost::relieveMemory(MemoryRelief relief, bool complete)
{
    if (relief != MemoryRelief::Page && relief != MemoryRelief::Tabs) {
        constexpr usize working = 64u << 10;
        void* const probe = memory::tryAllocate(Pool::Base, working);
        if (!probe)
            return;
        memory::deallocate(Pool::Base, probe, working);
    }
    switch (relief) {
    case MemoryRelief::Caches:
        purgeRasterTiles();
        postRelief(CommandType::Purge, complete);
        break;
    case MemoryRelief::Media:
        media::relieveMseMemory();
        postRelief(CommandType::RestMedia, complete);
        break;
    case MemoryRelief::Tabs: {
        bool wake;
        {
            platform::MutexLocker locker(m_mutex);
            m_memoryLow = true;
            wake = claimWake();
        }
        if (wake)
            m_listener.hostHasMessages();
        break;
    }
    case MemoryRelief::Scripts:
        js::requestCollection(m_scripts.raw(), complete);
        break;
    case MemoryRelief::Page: {
        Command* const command = __atomic_exchange_n(&m_releaseCommand, static_cast<Command*>(nullptr), __ATOMIC_ACQ_REL);
        if (!command)
            break;
        platform::setAwaitsRelease(true);
        command->complete = complete;
        command->interruption = m_scripts.requestInterruption();
        js::requestInterrupt(m_scripts.raw());
        post(command);
        break;
    }
    case MemoryRelief::Count:
        break;
    }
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
    if (m_memoryLow) {
        m_memoryLow = false;
        HostMessage message {};
        message.type = MessageType::MemoryLow;
        output.push(move(message));
    }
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
        const paint::SceneView view { { scene.scrollX, scene.scrollY, m_screen.width / pageScale, (m_screen.height + m_screen.revealedHeight) / pageScale },
            pageScale * m_screen.pixelRatio, scene.canvasColor };
        state.scene = m_compositor.compose(scene.list, scene.scrollX, scene.scrollY, view, now);
        if (m_compositor.takeWithdrawnAnimations())
            m_active->page->resumeAnimations();
        if (m_compositor.takeWithdrawnSurfaces())
            m_active->page->repaintLiveCanvases();
        m_active->page->setAnchorsDetached(state.documentId, m_compositor.anchorsDetached());
        state.touchMap = m_active->page->touchMap(state.documentId);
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
    if (!m_active) {
        if (m_compositeLayers)
            publishScene(move(message), RasterScene {});
        else
            push(move(message));
        return;
    }
    const page::Page& page = *m_active->page;
    const page::Content* content = page.content();
    bool crossDocLoading = page.isLoading() && content
        && page.provisionalUrl().withoutFragment() != content->url().withoutFragment();
    bool staleHomeContent = crossDocLoading
        && content->url().scheme() == StringView("about")
        && (content->url().pathname() == StringView("home") || content->url().pathname() == StringView("matterhorn"));
    const page::Content* visibleContent = staleHomeContent ? nullptr : content;
    state.generation = page.generation();
    state.finishedPan = m_finishedPan;
    state.documentId = visibleContent ? visibleContent->documentId() : 0;
    state.loading = page.isLoading();
    state.showsReader = page.showsReader();
    state.canGoBack = page.canGoBack();
    state.canGoForward = page.canGoForward();
    state.hasContent = visibleContent != nullptr;
    state.tab = m_active->id;
    state.error = m_active->error;
    if (state.loading)
        copyText(state.url, page.provisionalUrl().href());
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
        state.scrollX = visibleContent->scrollX();
        state.scrollY = visibleContent->scrollY();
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

void EngineHost::Tab::pageMiniAppEvent(u32 documentId, StringView name, StringView json)
{
    bool wake;
    {
        platform::MutexLocker locker(host.m_mutex);
        if (host.m_closing || host.m_pendingMiniAppEvents >= 128)
            return;
        HostMessage message {};
        message.type = MessageType::MiniAppEvent;
        message.miniAppDocumentId = documentId;
        copyText(message.miniAppEventName, name);
        copyText(message.miniAppEventData, json);
        wake = host.claimWake();
        host.m_messages.push(move(message));
        ++host.m_pendingMiniAppEvents;
    }
    if (wake)
        host.m_listener.hostHasMessages();
}

page::PageClient* EngineHost::Tab::pageOpening(page::Page&, bool, bool noopener)
{
    Tab* tab = constructAt<Tab>(memory::allocate(Pool::Base, sizeof(Tab)), host, __atomic_add_fetch(&host.m_lastTab, 1u, __ATOMIC_RELAXED));
    tab->scriptOpened = true;
    tab->opener = noopener ? 0 : id;
    tab->session = session;
    HostMessage message {};
    message.type = MessageType::TabOpened;
    message.tab = tab->id;
    message.openerTab = id;
    host.push(move(message));
    return tab;
}

void EngineHost::Tab::pageClosed(page::Page&)
{
    host.forgetTab(*this);
}

void EngineHost::Tab::pageFocus(page::Page& focused)
{
    if (!page) {
        page = &focused;
        host.m_tabs.push(this);
        host.rememberScripts(*this);
    }
    if (!isActive())
        host.activateTab(this);
}

bool EngineHost::Tab::pageDownloadRequested(page::Page& source, page::DownloadRequest&& request)
{
    if (!host.m_offersDownloads)
        return false;
    host.offerDownload(*this, source.isDesktopMode(), move(request));
    return true;
}

void EngineHost::Tab::pageNavigationStarted(const net::Url&)
{
    error = net::NetError::None;
    navigating = true;
    pageTextInput(page::TextInputState {});
    pageContentChanged();
}

void EngineHost::Tab::pageContentChanged()
{
    if (!page)
        return;
    host.reportTabIfChanged(*this);
    if (isActive())
        host.publishState();
}

void EngineHost::Tab::pageNavigationFinished(net::NetError result)
{
    error = result;
    navigating = false;
    if (isActive())
        host.reclaimClosedPage();
    pageContentChanged();
    if (!isActive())
        host.scheduleFreezing();
}

void EngineHost::Tab::pageScrollRequested(float x, float y)
{
    const auto* content = isActive() ? page->content() : nullptr;
    if (!content)
        return;
    HostMessage message {};
    message.type = MessageType::Scroll;
    message.scrollDocumentId = content->documentId();
    message.scrollRequest = ++host.m_scrollRequest;
    scrollRequest = message.scrollRequest;
    message.x = x;
    message.y = y;
    host.push(move(message));
}

bool EngineHost::Tab::pagePanStarted(const page::PanGesture& gesture)
{
    const auto* content = isActive() ? page->content() : nullptr;
    if (!content)
        return false;
    HostMessage message {};
    message.type = MessageType::Pan;
    message.panDocumentId = content->documentId();
    message.pan = gesture;
    host.push(move(message));
    return true;
}

void EngineHost::Tab::pagePanMoved(u64 scroller, float x, float y)
{
    if (!isActive())
        return;
    HostMessage message {};
    message.type = MessageType::PanMoved;
    message.panDocumentId = page->content() ? page->content()->documentId() : 0;
    message.pan.scroller = scroller;
    message.pan.scrollX = x;
    message.pan.scrollY = y;
    host.push(move(message));
}

void EngineHost::Tab::pageZoomRequested(const page::TouchZoom& zoom)
{
    if (!isActive())
        return;
    HostMessage message {};
    message.type = MessageType::Zoom;
    message.zoomDocumentId = page->content() ? page->content()->documentId() : 0;
    message.zoom = zoom;
    host.push(move(message));
}

bool EngineHost::Tab::pageFullscreenRequested(bool enter)
{
    if (!host.m_supportsFullscreen || !isActive())
        return false;
    HostMessage message {};
    message.type = MessageType::Fullscreen;
    message.fullscreen = enter;
    host.push(move(message));
    return true;
}

void EngineHost::Tab::pageOpenExternal(const net::Url& url)
{
    if (!isActive())
        return;
    HostMessage message {};
    message.type = MessageType::External;
    copyText(message.text, url.href());
    host.push(move(message));
}

void EngineHost::Tab::pageTextInput(page::TextInputState&& state)
{
    if (!isActive())
        return;
    HostMessage message {};
    message.type = MessageType::TextInput;
    message.textInput = move(state);
    host.push(move(message));
}

void EngineHost::Tab::pageChoices(page::ChoiceList&& list)
{
    if (!isActive())
        return;
    HostMessage message {};
    message.type = MessageType::Choices;
    message.choices = move(list);
    host.push(move(message));
}

void EngineHost::Tab::pageChooseFiles(page::FileRequest&& request)
{
    if (!isActive())
        return;
    HostMessage message {};
    message.type = MessageType::Files;
    message.fileRequest = move(request);
    host.push(move(message));
}

bool EngineHost::Tab::pageDialog(script::DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result)
{
    if (!isActive())
        return false;
    HostMessage request {};
    request.type = MessageType::Dialog;
    request.dialog = kind;
    copyText(request.text, message);
    copyText(request.defaultText, defaultValue);
    {
        platform::MutexLocker locker(host.m_mutex);
        if (host.m_closing)
            return false;
        host.m_dialogWaiting = true;
        host.m_dialogAnswered = false;
    }
    host.push(move(request));
    platform::MutexLocker locker(host.m_mutex);
    while (!host.m_dialogAnswered && !host.m_closing)
        host.m_dialogCondition.wait(host.m_mutex);
    host.m_dialogWaiting = false;
    if (!host.m_dialogAnswered)
        return false;
    result = move(host.m_dialogAnswer);
    return host.m_dialogAccepted;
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
