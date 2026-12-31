#include "page/page.h"
#include "net/cors.h"
#include "dom/xml.h"

#include "net/mime_type.h"
#include "net/hsts.h"
#include "platform/browser_identity.h"
#include "platform/clock.h"
#include "platform/system_memory.h"
#include "platform/trace.h"

namespace mh::page {

namespace {

bool isNavigableScheme(StringView scheme)
{
    return scheme == StringView("http") || scheme == StringView("https") || scheme == StringView("data") || scheme == StringView("about") || scheme == StringView("blob");
}

bool isAsciiDigit(char c)
{
    return c >= '0' && c <= '9';
}

bool looksLikeHostAndPort(StringView text, StringView scheme)
{
    if (text.length() <= scheme.length() + 1)
        return false;
    usize index = scheme.length() + 1;
    if (!isAsciiDigit(text[index]))
        return false;
    while (index < text.length() && isAsciiDigit(text[index]))
        ++index;
    return index == text.length() || text[index] == '/' || text[index] == '?' || text[index] == '#';
}

void appendText(Vector<char>& output, StringView text)
{
    output.append(text.data(), text.length());
}

void appendEscaped(Vector<char>& output, StringView text)
{
    for (char c : text) {
        switch (c) {
        case '<':
            appendText(output, "&lt;");
            break;
        case '>':
            appendText(output, "&gt;");
            break;
        case '&':
            appendText(output, "&amp;");
            break;
        case '"':
            appendText(output, "&quot;");
            break;
        default:
            output.push(c);
            break;
        }
    }
}

void appendQueryComponent(Vector<char>& output, StringView text)
{
    static const char kHex[] = "0123456789ABCDEF";
    for (char c : text) {
        u8 byte = static_cast<u8>(c);
        if ((byte >= 'a' && byte <= 'z') || (byte >= 'A' && byte <= 'Z') || isAsciiDigit(c) || c == '-' || c == '_' || c == '.' || c == '~') {
            output.push(c);
        } else if (c == ' ') {
            output.push('+');
        } else {
            output.push('%');
            output.push(kHex[byte >> 4]);
            output.push(kHex[byte & 15]);
        }
    }
}

bool hasFragment(const net::Url& url)
{
    return !url.hash().isEmpty();
}

u32 allocateDocumentId()
{
    static u32 last;
    return __atomic_add_fetch(&last, 1u, __ATOMIC_RELAXED);
}

constexpr StringView kSearchPrefix = "https://html.duckduckgo.com/html/?q=";

}

static u32 nextWindowSet()
{
    static u32 last = 0;
    return __atomic_add_fetch(&last, 1u, __ATOMIC_RELAXED);
}

Page::WindowSet::WindowSet()
    : id(nextWindowSet())
{
}

void Page::WindowSet::destroy(WindowSet* set)
{
    destroyAt(set);
    memory::deallocate(Pool::Base, set, sizeof(WindowSet));
}

Page::Page(net::NetworkContext& network, text::FontContext& fonts, PageClient& client, script::ScriptRuntime* runtime, bool compositeFixed)
    : m_windows(Ref<WindowSet>::adopt(constructAt<WindowSet>(memory::allocate(Pool::Base, sizeof(WindowSet)))))
    , m_network(network)
    , m_fonts(fonts)
    , m_client(client)
    , m_runtime(runtime)
    , m_compositeFixed(compositeFixed)
    , m_loader(network, *this)
{
    m_contextId = contentAllocateContext();
    m_group = m_contextId;
    m_windows->focusedContext = m_contextId;
    m_windows->pages.push(this);
    if (m_runtime) {
        m_session = m_runtime->openSession();
        m_runtime->addExhaustionHandler(&memoryExhausted, this);
    }
}

Page::Page(Page& opener, PageClient& client)
    : m_windows(opener.m_windows)
    , m_network(opener.m_network)
    , m_fonts(opener.m_fonts)
    , m_client(client)
    , m_runtime(opener.m_runtime)
    , m_compositeFixed(opener.m_compositeFixed)
    , m_loader(opener.m_network, *this)
{
    m_scriptOpened = true;
    m_privateStorage = opener.m_privateStorage;
    m_windows->pages.push(this);
    if (m_runtime) {
        m_session = m_runtime->openSession();
        m_runtime->addExhaustionHandler(&memoryExhausted, this);
    }
}

Page::~Page()
{
    if (!m_scriptOpened && !m_keepsWindows) {
        for (usize index = m_windows->pages.size(); index; --index) {
            Page* window = m_windows->pages[index - 1];
            if (window != this)
                destroyWindow(*window);
        }
    }
    m_network.loop.cancel(m_scriptTimer);
    m_network.loop.cancel(m_traversalTimer);
    m_network.loop.cancel(m_connectionTimer);
    m_loader.cancel();
    discardPending(false);
    leaveReader();
    if (m_current) {
        destroyAt(m_current);
        memory::deallocate(Pool::Base, m_current, sizeof(Content));
    }
    for (usize index = 0; index < m_windows->pages.size(); ++index) {
        if (m_windows->pages[index] == this) {
            m_windows->pages.remove(index);
            break;
        }
    }
    if (m_runtime) {
        m_runtime->removeExhaustionHandler(this);
        m_runtime->closeSession(m_session);
    }
}

void Page::destroyWindow(Page& window)
{
    MH_CHECK(window.m_scriptOpened);
    window.m_closed = true;
    window.m_loader.cancel();
    window.discardPending(false);
    window.leaveReader();
    if (window.m_current)
        window.m_current->unload();
    window.m_client.pageClosed(window);
    destroyAt(&window);
    memory::deallocate(Pool::Base, &window, sizeof(Page));
}

void Page::memoryExhausted(void* self, u32 session)
{
    Page& page = *static_cast<Page*>(self);
    if (page.m_windows->pages.isEmpty() || page.m_windows->pages[0] != &page)
        return;
    bool concerned = !session;
    for (const Page* window : page.m_windows->pages)
        concerned = concerned || window->m_session == session;
    if (concerned)
        page.scheduleScriptAction(ScriptAction::ReleaseMemory);
}

Content* Page::createContent(const net::Url& url)
{
    ContentClient& client = *this;
    auto* content = constructAt<Content>(memory::allocate(Pool::Base, sizeof(Content)), m_network, m_fonts, m_windows->sheets, client, m_runtime, url.clone(), m_screen, allocateDocumentId(), m_compositeFixed);
    content->m_sandboxFlags = m_popupSandbox;
    content->m_opaqueOrigin = (m_popupSandbox & Content::kSandboxOrigin) || (url.scheme() != "http" && url.scheme() != "https");
    if (content->m_opaqueOrigin) {
        net::Url origin;
        net::Url::parse("about:blank", nullptr, origin);
        content->setOriginOverride(origin);
    }
    content->m_desktopLayout = m_desktopMode;
    content->m_frameId = m_contextId;
    content->setVisible(m_visible, false);
    content->setFrozen(m_frozen);
    return content;
}

u32 Page::contentAllocateContext()
{
    static u32 next = 1;
    u32 id = __atomic_load_n(&next, __ATOMIC_RELAXED);
    while (id && !__atomic_compare_exchange_n(&next, &id, id + 1, true, __ATOMIC_RELAXED, __ATOMIC_RELAXED)) { }
    return id;
}

Page* Page::windowPage(u32 id) const
{
    for (auto* page : m_windows->pages) {
        if (page->m_contextId == id)
            return page;
    }
    return nullptr;
}

Content* Page::contentWindow(u32 id) const
{
    auto find = [&](Page* page) -> Content* {
        if (page->m_closed || page->m_group != m_group)
            return nullptr;
        auto* active = page->m_pendingEntered && page->m_pending ? page->m_pending : page->m_current ? page->document() : page->m_pending;
        return active ? active->contextInTree(id, true) : nullptr;
    };
    for (auto* page : m_windows->pages) {
        if (auto* content = find(page))
            return content;
    }
    return nullptr;
}

u32 Page::contentNamedWindow(StringView name) const
{
    auto find = [&](Page* page) {
        auto* content = page->m_current ? page->document() : page->m_pending;
        return !page->m_closed && !page->m_closing && page->m_group == m_group && content ? content->namedContextInTree(name) : ~0u;
    };
    for (auto* page : m_windows->pages) {
        if (auto id = find(page); id != ~0u)
            return id;
    }
    return ~0u;
}

bool Page::contentOpenWindow(Content& source, StringView name, NavigationRequest* request, u32& id, bool noopener, bool popup)
{
    id = contentAllocateContext();
    if (!id)
        return false;
    PageClient* client = m_client.pageOpening(*this, popup, noopener);
    if (!client)
        return false;
    auto* page = new (memory::allocate(Pool::Base, sizeof(Page)), PlacementTag {}) Page(*this, *client);
    page->m_group = noopener ? id : m_group;
    page->m_contextId = id;
    if (m_runtime && !noopener)
        m_runtime->copySession(m_session, page->m_session);
    page->m_popup = popup;
    page->m_opener = noopener ? ~0u : source.m_frameId;
    page->m_popupSandbox = source.m_sandboxFlags & Content::kSandboxPropagate ? source.m_sandboxFlags : 0;
    page->m_screen = m_screen;
    page->m_desktopMode = m_desktopMode;
    page->m_loads.setUserAgent(m_loads.userAgent());
    if (!name.equalsIgnoringAsciiCase("_blank"))
        page->m_name.append(name.data(), name.length());
    net::Url blank;
    net::Url::parse("about:blank", nullptr, blank);
    page->m_pending = page->createContent(blank);
    page->m_pending->m_openerPolicy = source.m_frameTree->m_openerPolicy;
    page->m_pending->inheritWindow(source.source(), page->m_popupSandbox);
    page->m_pending->m_initialWindow = true;
    page->m_pending->begin(ContentKind::Html, "UTF-8");
    page->m_pending->finish();
    if (page->m_current && page->m_current->m_script) {
        page->m_current->m_contentLoaded = true;
        page->m_current->m_windowLoaded = true;
        page->m_current->m_script->dispatchWindowEvent("DOMContentLoaded");
        page->m_current->m_script->dispatchWindowEvent("load");
    }
    m_windows->focusedContext = id;
    client->pageFocus(*page);
    if (page->m_closed)
        return false;
    if (request && request->url.href() != "about:blank") {
        if (request->url.scheme() != "javascript")
            page->contentNavigate(*page->m_current, move(*request));
        else if (source.sharesOrigin(*page->m_current))
            page->m_current->queueJavascriptUrl(request->url);
    }
    return true;
}

bool Page::contentWindowClosed(u32 id) const
{
    auto* page = windowPage(id);
    return page ? page->m_closing || page->m_closed : !contentWindow(id);
}

u32 Page::contentOpener(u32 id, bool disown)
{
    auto* page = windowPage(id);
    if (!page || page->m_group != m_group)
        return ~0u;
    if (disown || !contentWindow(page->m_opener))
        page->m_opener = ~0u;
    return page->m_opener;
}

StringView Page::contentWindowName(const StringView* value)
{
    if (value) {
        m_name.clear();
        m_name.append(value->data(), value->length());
    }
    return StringView(m_name.data(), m_name.size());
}

void Page::contentWindowAction(u32 id, u32 action)
{
    auto* page = windowPage(id);
    if (!page || page->m_group != m_group || page->m_closed)
        return;
    if (action == 0) {
        if (!page->m_scriptOpened || page->m_closing)
            return;
        page->m_closing = true;
        page->scheduleScriptAction(ScriptAction::Close);
    } else if (action == 1) {
        m_windows->focusedContext = id;
        page->m_client.pageFocus(*page);
    }
}

bool Page::closeWindow()
{
    leaveReader();
    if (m_current && !m_current->prepareToUnload()) {
        m_closing = false;
        return false;
    }
    m_closing = false;
    m_closed = true;
    m_loader.cancel();
    discardPending(false);
    if (m_current) {
        m_current->unload();
        destroyAt(m_current);
        memory::deallocate(Pool::Base, m_current, sizeof(Content));
        m_current = nullptr;
    }
    auto* focus = windowPage(m_opener);
    if (m_windows->focusedContext == m_contextId) {
        auto* target = focus && !focus->m_closed ? focus : m_windows->pages[0];
        if (target != this) {
            m_windows->focusedContext = target->m_contextId;
            target->m_client.pageFocus(*target);
        }
    }
    return true;
}

void Page::discardPending(bool restoreVisibility)
{
    if (!m_pending)
        return;
    destroyAt(m_pending);
    memory::deallocate(Pool::Base, m_pending, sizeof(Content));
    m_pending = nullptr;
    m_pendingImage = false;
    bool entered = m_pendingEntered;
    m_pendingEntered = false;
    m_pendingRecorded = false;
    if (entered && restoreVisibility && m_current)
        m_current->setVisible(m_visible);
}

void Page::setScreen(const Screen& screen)
{
    if (screen == m_screen)
        return;
    m_screen = screen;
    if (m_pending)
        m_pending->setPendingScreen(m_screen);
    if (!m_current)
        return;
    m_current->layout(m_screen);
    ++m_generation;
    m_client.pageContentChanged();
}

void Page::launchMiniApp(StringView input)
{
    net::Url url;
    if (!net::Url::parse(input, nullptr, url) || url.scheme() != "https"
        || !url.username().isEmpty() || !url.password().isEmpty())
        return;
    Vector<char, Pool::Network> origin;
    net::serializeOrigin(url, origin);
    net::Url trustedOrigin;
    if (!net::Url::parse(StringView(origin.data(), origin.size()), nullptr, trustedOrigin))
        return;
    reset();
    m_miniAppOrigin = move(trustedOrigin);
    navigate(url, true);
}

void Page::sendMiniAppEvent(u32 documentId, StringView name, StringView json)
{
    auto* content = m_pendingEntered ? m_pending : m_current;
    if (content && content->documentId() == documentId && content->m_miniAppBridge
        && !content->m_unloaded && content->script())
        content->script()->receiveMiniAppEvent(name, json);
}

void Page::contentMiniAppEvent(const Content& content, StringView name, StringView json)
{
    if (contentBroadcastActive(content))
        m_client.pageMiniAppEvent(content.documentId(), name, json);
}

bool Page::loadInput(StringView input)
{
    StringView text = input.trimmedAsciiWhitespace();
    if (text.isEmpty())
        return false;
    net::Url url;
    if (net::Url::parse(text, nullptr, url) && !looksLikeHostAndPort(text, url.scheme())) {
        if (isNavigableScheme(url.scheme()) || text.find(StringView("://")) != StringView::kNotFound || url.scheme() == StringView("mailto") || url.scheme() == StringView("tel") || url.scheme() == StringView("sms"))
            return startNavigation(url, NavigationKind::Normal, 0, true, false);
    }
    Vector<char> composed;
    bool hostLike = text.find(' ') == StringView::kNotFound && (text.find('.') != StringView::kNotFound || text.find(':') != StringView::kNotFound || text.startsWith("localhost"));
    if (hostLike) {
        appendText(composed, "https://");
        appendText(composed, text);
        net::Url candidate;
        if (net::Url::parse(StringView(composed.data(), composed.size()), nullptr, candidate))
            return startNavigation(candidate, NavigationKind::Normal, 0, true, true);
        composed.clear();
    }
    appendText(composed, kSearchPrefix);
    appendQueryComponent(composed, text);
    net::Url search;
    if (!net::Url::parse(StringView(composed.data(), composed.size()), nullptr, search))
        return false;
    return startNavigation(search, NavigationKind::Normal, 0, true, false);
}

bool Page::navigate(const net::Url& url, bool userActivated)
{
    return startNavigation(url, NavigationKind::Normal, 0, userActivated, false);
}

void Page::stop()
{
    if (!m_loading)
        return;
    if (m_pendingEntered || m_currentReceiving) {
        activeContent()->scriptStop();
        return;
    }
    m_loader.cancel();
    discardPending();
    m_loading = false;
    abandonNavigation(net::NetError::Aborted);
}

void Page::purgeSvgCache()
{
    m_windows->sheets.releaseUnused();
    for (auto* window : m_windows->pages) {
        if (window->m_current)
            window->m_current->purgeSvgCache();
        if (window->m_pending)
            window->m_pending->purgeSvgCache();
    }
}

void Page::reset()
{
    m_miniAppOrigin = {};
    m_network.loop.cancel(m_scriptTimer);
    m_scriptTimer = net::TimerId();
    m_scriptAction = ScriptAction::None;
    m_loader.cancel();
    discardPending();
    m_loading = false;
    m_currentReceiving = false;
    m_pendingUrl = net::Url();
    leaveReader();
    if (m_current) {
        m_client.pageTextInput(TextInputState {});
        destroyAt(m_current);
        memory::deallocate(Pool::Base, m_current, sizeof(Content));
        m_current = nullptr;
    }
    m_history.clear();
    m_historyIndex = 0;
    m_network.loop.cancel(m_traversalTimer);
    m_traversalTimer = net::TimerId();
    m_traversals.clear();
    ++m_generation;
}

FindResult Page::findText(StringView text, bool forward)
{
    FindResult result;
    Vector<u16, Pool::Layout> folded;
    Content::foldSearchText(text, folded);
    if (!m_current || folded.isEmpty()) {
        resetFind();
        return result;
    }
    Vector<TextMatch, Pool::Layout> matches;
    m_current->findText(folded, matches);
    const usize count = matches.size();
    const bool continues = m_findDocument == m_current->documentId();
    const bool repeats = continues && folded.size() == m_findText.size() && !memcmp(folded.data(), m_findText.data(), folded.size() * sizeof(u16));
    usize selected = count;
    for (usize index = 0; continues && index < count; ++index) {
        const auto& previous = matches[index].content->textMatch().start;
        if (previous.node && previous.node == matches[index].range.start.node && previous.offset == matches[index].range.start.offset) {
            selected = !repeats ? index : forward ? (index + 1) % count : (index + count - 1) % count;
            break;
        }
    }
    const auto place = [&](const TextMatch& match, PlaneRect& rect) {
        if (!match.content->textMatchRect(match.range, rect))
            return false;
        for (const Content* content = match.content; content != m_current; content = content->m_embedder) {
            PlaneTransform transform;
            if (!content->m_embedder || !content->frameToParent(transform))
                return false;
            rect = transform.bounds(rect.x, rect.y, rect.width, rect.height);
        }
        return true;
    };
    for (usize index = 0; selected == count && index < count; ++index) {
        PlaneRect rect;
        if (place(matches[index], rect) && rect.y + rect.height > 0)
            selected = index;
    }
    if (selected == count)
        selected = 0;
    m_current->clearTextMatch();
    m_findText = move(folded);
    m_findDocument = m_current->documentId();
    if (!count)
        return result;
    const TextMatch& match = matches[selected];
    match.content->showTextMatch(match.range);
    result.count = static_cast<u32>(count);
    result.index = static_cast<u32>(selected + 1);
    if (place(match, result.rect)) {
        result.rect.x += m_current->scrollX();
        result.rect.y += m_current->scrollY();
    }
    flush();
    return result;
}

void Page::resetFind()
{
    m_findText.clear();
    m_findDocument = 0;
    if (m_current) {
        m_current->clearTextMatch();
        flush();
    }
}

bool Page::selectedText(Vector<char>& text)
{
    return m_current && m_current->selectedText(text);
}

bool Page::selectTextAt(float x, float y)
{
    return m_current && m_current->selectTextAt(x, y);
}

void Page::clearSelection()
{
    if (m_current)
        m_current->clearSelection();
}

void Page::setPrivateStorage(const Ref<script::PrivateStorage>& storage)
{
    MH_CHECK(!m_current && !m_pending);
    m_privateStorage = storage;
}

bool Page::chooseDesktopMode(const net::Url& url)
{
    if (url.scheme() != "http" && url.scheme() != "https")
        return false;
    const bool desktop = m_client.pageWantsDesktop(url);
    if (desktop == m_desktopMode)
        return false;
    m_desktopMode = desktop;
    m_loads.setUserAgent(desktop ? platform::desktopCompatibilityUserAgent() : StringView());
    return true;
}

void Page::abandonNavigation(net::NetError error)
{
    if (m_current)
        chooseDesktopMode(m_current->url());
    m_client.pageNavigationFinished(error);
}

void Page::reload()
{
    if (m_history.isEmpty())
        return;
    const net::Url url = m_history[m_historyIndex].page->url.clone();
    startNavigation(url, NavigationKind::Reload, m_historyIndex, true, false);
}

bool Page::goBack()
{
    if (!canGoBack())
        return false;
    return traverse(m_historyIndex - 1);
}

bool Page::goForward()
{
    if (!canGoForward())
        return false;
    return traverse(m_historyIndex + 1);
}

bool Page::traverse(usize index)
{
    if (index >= m_history.size())
        return false;
    leaveReader();
    Content* content = activeContent();
    if (!content || m_history[index].page->documentId != content->m_history->documentId) {
        const net::Url url = m_history[index].page->url.clone();
        return startNavigation(url, NavigationKind::History, index, content && content->scriptHasUserActivation(), false);
    }
    cancelPendingNavigation(*content);
    if (content == m_pending)
        enterPendingHistory();
    saveScrollPosition();
    const Ref<HistoryRecord> page = m_history[index].page;
    Vector<Ref<HistoryRecord>> frames;
    for (const auto& record : m_history[index].frames)
        frames.push(record);
    m_historyIndex = index;
    if (content->m_history.get() != page.get())
        content->showHistory(page);
    content->traverseFrames(frames);
    m_client.pageContentChanged();
    return true;
}

void Page::setScrollPosition(float x, float y)
{
    if (!m_current)
        return;
    if (x != m_current->scrollX() || y != m_current->scrollY())
        m_restoringScroll = false;
    m_current->acceptScrollPosition(x, y);
}

void Page::setVisualViewport(float scale, float width, float height)
{
    if (m_current)
        m_current->setVisualViewport(scale, width, height);
}

void Page::scrollPannedElement(u64 scroller, float x, float y)
{
    if (m_current)
        m_current->scrollPannedElement(scroller, x, y);
}

void Page::resumeAnimations()
{
    if (m_current)
        m_current->resumeAnimations();
}

void Page::repaintLiveCanvases()
{
    if (m_current)
        m_current->repaintLiveCanvases();
}

void Page::setAnchorsDetached(u32 documentId, bool detached)
{
    if (m_current && m_current->documentId() == documentId)
        m_current->setAnchorsDetached(detached);
}

void Page::startPan(u32 documentId, u32 identifier, u64 scroller, bool horizontal)
{
    if (m_current && m_current->documentId() == documentId)
        m_current->startPan(identifier, scroller, horizontal);
}

Ref<TouchMap> Page::touchMap(u32 documentId)
{
    return m_current && m_current->documentId() == documentId ? m_current->touchMap() : Ref<TouchMap>();
}

void Page::finishPan()
{
    if (m_current)
        m_current->finishPan();
}

void Page::setVisible(bool visible)
{
    m_visible = visible;
    if (m_current && !m_pendingEntered)
        m_current->setVisible(visible);
    if (m_pending)
        m_pending->setVisible(visible);
    if (m_pending && visible)
        m_pending->showParsedContent();
}

void Page::setFrozen(bool frozen)
{
    if (m_frozen == frozen)
        return;
    m_frozen = frozen;
    if (m_current)
        m_current->setFrozen(frozen);
    if (m_pending)
        m_pending->setFrozen(frozen);
    m_network.loop.cancel(m_connectionTimer);
    m_connectionTimer = {};
    if (frozen) {
        m_loads.hold();
        m_connectionTimer = m_network.loop.schedule(kFrozenConnectionLifetime, &dropConnections, this);
    } else {
        m_loads.release();
    }
}

void Page::dropConnections(void* opaque)
{
    auto& page = *static_cast<Page*>(opaque);
    page.m_connectionTimer = {};
    page.m_loads.dropConnections();
}

void Page::copyHistory(Vector<HistoryEntry>& entries, usize& index)
{
    saveScrollPosition();
    index = 0;
    const HistoryRecord* previous = nullptr;
    for (usize step = 0; step < m_history.size(); ++step) {
        const HistoryRecord* record = m_history[step].page.get();
        if (record != previous) {
            HistoryEntry entry;
            entry.url = record->url.clone();
            entry.title.append(record->title.data(), record->title.size());
            entry.state.append(record->state.data(), record->state.size());
            entry.document = record->documentId;
            entry.scrollX = record->scrollX;
            entry.scrollY = record->scrollY;
            entry.manualScrollRestoration = record->manualScrollRestoration;
            entries.push(move(entry));
            previous = record;
        }
        if (step == m_historyIndex)
            index = entries.size() - 1;
    }
}

bool Page::restoreHistory(const Vector<HistoryEntry>& entries, usize index)
{
    if (index >= entries.size() || entries.size() > kMaximumHistory)
        return false;
    reset();
    u32 previous = 0;
    u32 documentId = 0;
    for (usize step = 0; step < entries.size(); ++step) {
        const HistoryEntry& entry = entries[step];
        if (!step || entry.document != previous)
            documentId = allocateDocumentId();
        previous = entry.document;
        auto record = HistoryRecord::create(0, documentId, entry.url);
        record->title.append(entry.title.data(), entry.title.size());
        record->state.append(entry.state.data(), entry.state.size());
        record->scrollX = entry.scrollX;
        record->scrollY = entry.scrollY;
        record->manualScrollRestoration = entry.manualScrollRestoration;
        m_history.push(HistoryStep { move(record), {} });
    }
    m_historyIndex = index;
    const net::Url url = entries[index].url.clone();
    return startNavigation(url, NavigationKind::History, index, false, false);
}

bool Page::targetAt(float x, float y, PageTarget& target)
{
    return m_current && m_current->targetAt(x, y, target.link, target.linkText, target.image);
}

bool Page::hasArticle()
{
    if (!m_current || m_covered || m_pending)
        return false;
    flush();
    return ArticleParser(*m_current).find();
}

bool Page::showReader(const ReaderStyle& style)
{
    if (m_covered) {
        restyleReader(style);
        return true;
    }
    if (!m_current || m_pending)
        return false;
    flush();
    Vector<char> markup;
    {
        ArticleParser parser(*m_current);
        if (!parser.find())
            return false;
        parser.write(style, markup);
    }
    Content* reader = createContent(m_current->url());
    reader->m_runtime = nullptr;
    reader->m_desktopLayout = false;
    reader->m_sandboxFlags = static_cast<u16>(~0u);
    reader->m_opaqueOrigin = true;
    net::Url origin;
    net::Url::parse("about:blank", nullptr, origin);
    reader->setOriginOverride(origin);
    reader->m_documentReferrerPolicy = m_current->m_documentReferrerPolicy;
    reader->m_upgradesInsecure = m_current->m_upgradesInsecure;
    reader->begin(ContentKind::Html, "utf-8");
    reader->append(reinterpret_cast<const u8*>(markup.data()), markup.size());
    reader->finish();
    reader->layout(m_screen);
    saveScrollPosition();
    m_restoringScroll = false;
    if (m_current->wantsFullscreen())
        m_client.pageFullscreenRequested(false);
    m_client.pageTextInput(TextInputState {});
    resetFind();
    m_covered = m_current;
    m_current = reader;
    m_readerStyle = style;
    m_covered->setVisible(false);
    if (m_windows->pages.size() == 1)
        m_covered->setFrozen(true);
    ++m_generation;
    m_client.pageContentChanged();
    return true;
}

void Page::restyleReader(const ReaderStyle& style)
{
    if (m_readerStyle == style)
        return;
    m_readerStyle = style;
    dom::Element* first = nullptr;
    float before[4] {};
    dom::Element* body = dom::lastElementChild(dom::asNode(m_current->m_document.documentElement()));
    for (dom::Element* element = body ? dom::firstElementChild(dom::asNode(body)) : nullptr; element && m_current->scrollY() > 0; element = dom::nextElementSibling(element)) {
        if (m_current->scriptElementRect(element, before) && before[1] + before[3] > 0) {
            first = element;
            break;
        }
    }
    const char size[] = { '-', static_cast<char>('0' + (style.textStep < 0 ? -style.textStep : style.textStep)) };
    const StringView step(style.textStep < 0 ? size : size + 1, style.textStep < 0 ? 2 : 1);
    const StringView theme = style.dark ? StringView("dark") : StringView("light");
    dom::Element* root = m_current->m_document.documentElement();
    const auto write = [&](StringView name, StringView value) {
        lxb_dom_element_set_attribute(root, reinterpret_cast<const lxb_char_t*>(name.data()), name.length(), reinterpret_cast<const lxb_char_t*>(value.data()), value.length());
    };
    write("data-size", step);
    write("data-theme", theme);
    m_current->layoutChanged();
    m_current->update();
    float after[4] {};
    if (first && before[3] > 0 && m_current->scriptElementRect(first, after)) {
        const float passed = before[1] < 0 ? -before[1] / before[3] : 0;
        const float lead = before[1] < 0 ? 0 : before[1];
        m_current->applyViewportScroll(m_current->scrollX(), m_current->scrollY() + after[1] + passed * after[3] - lead);
    }
    ++m_generation;
    m_client.pageContentChanged();
}

void Page::leaveReader()
{
    if (!m_covered)
        return;
    resetFind();
    m_client.pageTextInput(TextInputState {});
    Content* reader = m_current;
    m_current = m_covered;
    m_covered = nullptr;
    reader->unload();
    destroyAt(reader);
    memory::deallocate(Pool::Base, reader, sizeof(Content));
    m_current->setFrozen(m_frozen);
    if (m_current->m_screen != m_screen)
        m_current->layout(m_screen);
    m_current->setVisible(m_visible);
    ++m_generation;
}

void Page::hideReader()
{
    if (!m_covered)
        return;
    leaveReader();
    flush();
    m_client.pageContentChanged();
}

bool Page::flush()
{
    if (!m_current || !m_current->needsUpdate())
        return false;
    if (!m_current->update())
        return false;
    ++m_generation;
    m_client.pageContentChanged();
    restoreScrollPosition(false);
    return true;
}

void Page::dialogKey(StringView key)
{
    if (m_current)
        m_current->dialogKey(key);
}

void Page::finishChoices(u32 documentId, u32 frame, u32 session, bool accepted, StringView chosen)
{
    if (m_current && m_current->documentId() == documentId)
        m_current->finishChoices(frame, session, accepted, chosen);
}

void Page::finishFiles(u32 documentId, u32 frame, u32 session, const Vector<ChosenFile>& files)
{
    if (m_current && m_current->documentId() == documentId)
        m_current->finishFiles(frame, session, files);
}

void Page::editTextInput(u32 documentId, const TextInputEdit& edit, StringView text)
{
    if (m_current && m_current->documentId() == documentId)
        m_current->editTextInput(edit, text);
}

bool Page::activate(float x, float y)
{
    if (!m_current)
        return false;
    if (!m_current->click(x, y))
        return true;
    net::Url target;
    StringView context;
    if (!m_current->linkAt(x, y, target, context))
        return false;
    if (target.scheme() == StringView("javascript"))
        return m_current->navigateLinkTarget(context, target);
    if (!context.isEmpty() && !context.equalsIgnoringAsciiCase("_self") && !context.equalsIgnoringAsciiCase("_parent")
        && !context.equalsIgnoringAsciiCase("_top"))
        return m_current->navigateLinkTarget(context, target);
    if (m_covered && isFragmentNavigation(m_current->url(), target)) {
        m_current->navigateToFragment(target, false);
        return true;
    }
    NavigationRequest request;
    request.source = document()->source();
    return startNavigation(target, NavigationKind::Normal, 0, true, false, &request);
}

void Page::touch(TouchPhase phase, const TouchInput* contacts, usize count, u32 documentId)
{
    if (m_current && m_current->documentId() == documentId)
        m_current->touch(phase, contacts, count);
}

bool Page::startNavigation(const net::Url& input, NavigationKind kind, usize historyIndex, bool userActivated, bool typed, NavigationRequest* request)
{
    net::Url url = input.clone();
    if (url.scheme() == StringView("javascript"))
        return false;
    if (!isNavigableScheme(url.scheme())) {
        m_client.pageOpenExternal(url);
        return true;
    }
    leaveReader();
    bool post = request && request->post;
    bool replace = (request && request->replace) || (m_current && m_current->m_initialWindow);
    m_network.loop.cancel(m_scriptTimer);
    m_scriptTimer = net::TimerId();
    m_scriptAction = ScriptAction::None;
    if (Content* content = activeContent(); !post && kind == NavigationKind::Normal && content && isFragmentNavigation(content->url(), url)) {
        cancelPendingNavigation(*content);
        content->navigateToFragment(url, replace);
        return true;
    }
    if (m_current && !m_current->prepareToUnload())
        return false;
    m_loader.cancel();
    discardPending();
    if (m_currentReceiving) {
        m_currentReceiving = false;
        m_current->endInput();
    }
    m_pendingBody.clear();
    m_pendingHeaders.clear();
    m_pendingReplace = replace;
    m_navigationOpenerPolicy = m_current ? m_current->m_openerPolicy : net::OpenerPolicy::UnsafeNone;
    m_navigationOpenerOrigin = m_current ? m_current->scriptOriginUrl().clone() : net::Url();
    m_navigationOpenerOpaque = !m_current || m_current->m_opaqueOrigin;
    m_navigationInitialBlank = m_current && m_current->m_initialWindow;
    m_navigationGroupSwitch = false;
    m_pendingUrl = url.clone();
    m_pendingSource = request ? request->source : Ref<DocumentSource>();
    if (kind != NavigationKind::Normal && historyIndex < m_history.size())
        m_pendingSource = m_history[historyIndex].page->source;
    m_pendingInitiator = net::Url();
    m_pendingReferrer = net::Url();
    m_pendingReferrerPolicy = request ? request->referrerPolicy : net::LoadOptions().referrerPolicy;
    if (kind != NavigationKind::Normal && historyIndex < m_history.size()) {
        const HistoryRecord& record = *m_history[historyIndex].page;
        m_pendingInitiator = record.initiator.clone();
        m_pendingReferrer = record.referrer.clone();
        m_pendingReferrerPolicy = record.referrerPolicy;
    } else if (!typed && m_current) {
        m_pendingInitiator = request && request->initiator.isValid() ? request->initiator.clone() : m_current->url().clone();
        m_pendingReferrer = request && request->referrer.isValid() ? request->referrer.clone() : m_current->url().clone();
    }
    m_pendingKind = kind;
    m_pendingHistoryIndex = historyIndex;
    m_pendingError = net::NetError::None;
    m_traceNavigation = platform::trace::beginNavigation(url.hostname(), url.pathname());
    m_navigationTiming = net::NavigationTiming {};
    m_navigationTiming.type = kind == NavigationKind::Reload ? 1 : kind == NavigationKind::History ? 2 : 0;
    m_httpsUpgradeFallback = typed;
    m_loading = true;
    if (chooseDesktopMode(url) && m_current && m_current->url().hostname() == url.hostname())
        m_modeChanged = true;
    m_client.pageNavigationStarted(url);
    if (url.scheme() == StringView("about")) {
        loadGenerated(url, StringView(), StringView());
        return true;
    }
    net::LoadOptions options;
    options.traceNavigation = m_traceNavigation;
    options.group = &m_loads;
    options.topLevelNavigation = true;
    options.userActivated = userActivated;
    options.siteForCookies = &url;
    if (m_modeChanged)
        options.cacheMode = net::CacheMode::Reload;
    else if (kind == NavigationKind::Reload)
        options.cacheMode = net::CacheMode::NoCache;
    else if (kind == NavigationKind::History)
        options.cacheMode = net::CacheMode::ForceCache;
    if (kind != NavigationKind::Reload) {
        options.initiator = m_pendingInitiator.isValid() ? &m_pendingInitiator : nullptr;
        options.referrer = m_pendingReferrer.isValid() ? &m_pendingReferrer : nullptr;
        options.referrerPolicy = m_pendingReferrerPolicy;
    }
    if (request && !typed && m_current)
        options.blobEntry = request->blob;
    if (post) {
        m_pendingBody = move(request->body);
        m_pendingHeaders.add("Content-Type", StringView(request->contentType.data(), request->contentType.size()));
        options.method = net::HttpMethod::Post;
        options.cacheMode = net::CacheMode::NoCache;
        options.headers = &m_pendingHeaders;
        options.body = m_pendingBody.data();
        options.bodyLength = m_pendingBody.size();
    }
    if (!m_loader.start(url, options))
        loadGenerated(url, "Page unavailable", StringView::fromCString(net::describeNetError(net::NetError::ConnectionFailed)));
    return true;
}

void Page::cancelPendingNavigation(const Content& content)
{
    if (&content == m_pending || m_currentReceiving)
        return;
    m_loader.cancel();
    discardPending();
    if (m_loading) {
        m_loading = false;
        abandonNavigation(net::NetError::Aborted);
    }
}

bool Page::restoresScroll(const HistoryRecord& record) const
{
    return m_pendingKind != NavigationKind::Normal && !record.manualScrollRestoration && (record.scrollX || record.scrollY);
}

void Page::saveScrollPosition()
{
    Content* content = m_pendingRecorded ? m_pending : m_current;
    if (!content || m_historyIndex >= m_history.size() || (content == m_current && m_restoringScroll))
        return;
    HistoryStep& step = m_history[m_historyIndex];
    if (step.page.get() != content->m_history.get())
        return;
    if (content == m_pending && restoresScroll(*step.page))
        return;
    content->saveHistoryScroll();
    content->saveFrameScroll(step.frames);
}

void Page::restoreScrollPosition(bool loaded)
{
    if (!m_restoringScroll || !m_current)
        return;
    if (!loaded) {
        script::ViewportMetrics metrics;
        m_current->scriptViewport(metrics);
        if (m_current->contentHeight() - metrics.height < m_restoreY || m_current->contentWidth() - metrics.width < m_restoreX)
            return;
    }
    m_restoringScroll = false;
    m_current->applyViewportScroll(m_restoreX, m_restoreY);
}

void Page::contentHistoryChanged(Content& content)
{
    if (&content == m_current)
        m_client.pageContentChanged();
}

void Page::addHistoryStep(const Ref<HistoryRecord>& record, const Ref<HistoryRecord>& previous, bool replace)
{
    if (m_history.isEmpty()) {
        if (!record->frameId)
            m_history.push(HistoryStep { record, {} });
        return;
    }
    const auto setFrame = [&](HistoryStep& step, const Ref<HistoryRecord>& value) {
        for (auto& frame : step.frames) {
            if (frame->frameId == value->frameId) {
                frame = value;
                return;
            }
        }
        step.frames.push(value);
    };
    const auto setPage = [&](HistoryStep& step) {
        if (step.page->documentId != record->documentId)
            step.frames.clear();
        step.page = record;
    };
    if (replace) {
        for (auto& step : m_history) {
            if (previous && step.page.get() == previous.get())
                setPage(step);
            for (auto& frame : step.frames) {
                if (previous && frame.get() == previous.get())
                    frame = record;
            }
        }
        if (record->frameId)
            setFrame(m_history[m_historyIndex], record);
        else
            setPage(m_history[m_historyIndex]);
        return;
    }
    if (record->frameId && previous)
        setFrame(m_history[m_historyIndex], previous);
    HistoryStep next { m_history[m_historyIndex].page, {} };
    for (const auto& frame : m_history[m_historyIndex].frames)
        next.frames.push(frame);
    if (record->frameId)
        setFrame(next, record);
    else
        setPage(next);
    while (m_history.size() > m_historyIndex + 1)
        m_history.pop();
    if (m_history.size() >= kMaximumHistory)
        m_history.remove(0);
    m_history.push(move(next));
    m_historyIndex = m_history.size() - 1;
}

void Page::mergeHistorySteps()
{
    for (usize index = 1; index < m_history.size();) {
        const HistoryStep& step = m_history[index];
        const HistoryStep& before = m_history[index - 1];
        bool same = step.page.get() == before.page.get();
        for (const auto& frame : step.frames) {
            for (const auto& other : before.frames)
                same = same && (other->frameId != frame->frameId || other.get() == frame.get());
        }
        if (!same) {
            ++index;
            continue;
        }
        const usize merged = m_historyIndex == index - 1 ? index : index - 1;
        m_history.remove(merged);
        if (m_historyIndex > index - 1)
            --m_historyIndex;
    }
}

void Page::adoptHistory(Content& content)
{
    if (m_pendingKind == NavigationKind::Normal || m_pendingHistoryIndex >= m_history.size())
        return;
    const auto& record = m_history[m_pendingHistoryIndex].page;
    if (content.accepts(*record))
        content.setHistory(record);
}

void Page::enforceOpenerPolicy(const net::Url& url, const net::HeaderList& headers)
{
    const auto policy = net::openerPolicy(url, headers);
    const bool opaque = url.scheme() != "http" && url.scheme() != "https";
    m_navigationGroupSwitch |= net::openerPolicyRequiresNewGroup(m_navigationOpenerPolicy, m_navigationOpenerOrigin,
        m_navigationOpenerOpaque, policy, url, opaque, m_navigationInitialBlank);
    m_navigationOpenerPolicy = policy;
    m_navigationOpenerOrigin = url.clone();
    m_navigationOpenerOpaque = opaque;
}

void Page::replaceBrowsingContext()
{
    const auto previous = m_contextId;
    m_contextId = contentAllocateContext();
    m_group = m_contextId;
    m_opener = ~0u;
    m_name.clear();
    if (m_windows->focusedContext == previous)
        m_windows->focusedContext = m_contextId;
    if (m_pending)
        m_pending->m_frameId = m_contextId;
}

void Page::enterPendingHistory()
{
    if (m_pendingRecorded)
        return;
    saveScrollPosition();
    m_pendingRecorded = true;
    const Ref<HistoryRecord> record = m_pending->m_history;
    record->initiator = m_pendingInitiator.clone();
    record->referrer = m_pendingReferrer.clone();
    record->referrerPolicy = m_pendingReferrerPolicy;
    if (m_pendingKind == NavigationKind::Normal || m_pendingHistoryIndex >= m_history.size()) {
        addHistoryStep(record, {}, m_pendingReplace);
        return;
    }
    m_historyIndex = m_pendingHistoryIndex;
    const Ref<HistoryRecord> previous = m_history[m_historyIndex].page;
    const u32 documentId = previous->documentId;
    for (auto& step : m_history) {
        if (step.page.get() == previous.get()) {
            step.page = record;
            step.frames.clear();
        } else if (step.page->documentId == documentId && m_pending->accepts(*step.page)) {
            step.page->documentId = m_pending->documentId();
            step.page->origin = record->origin.clone();
            step.frames.clear();
        }
    }
    record->documentId = m_pending->documentId();
    record->url = m_pending->url().clone();
    mergeHistorySteps();
}

void Page::onResourceRedirect(const net::Url& url, u16)
{
    enforceOpenerPolicy(m_pendingUrl, m_loader.responseHeaders());
    platform::trace::event("nav.redirect", m_traceNavigation, "host=%.*s path=%.*s", static_cast<int>(url.hostname().length()), url.hostname().data(), static_cast<int>(url.pathname().length()), url.pathname().data());
    ++m_navigationTiming.redirects;
    m_pendingUrl = url.clone();
    m_httpsUpgradeFallback = false;
    if (chooseDesktopMode(url))
        m_loader.setUserAgent(m_loads.userAgent());
    m_client.pageNavigationStarted(url);
}

void Page::onResourceResponse(const net::Url& url, u16 status, const net::HeaderList& headers)
{
    if (status == 204 || status == 205) {
        m_loader.cancel();
        m_loading = false;
        abandonNavigation(net::NetError::None);
        return;
    }
    net::MimeType mime;
    bool parsed = net::MimeType::extract(headers, mime);
    StringView essence = parsed ? mime.essence() : StringView();
    StringView disposition = headers.get("content-disposition").trimmedAsciiWhitespace();
    ContentKind contentKind;
    const bool attachment = disposition.length() >= 10 && disposition.substring(0, 10).equalsIgnoringAsciiCase("attachment");
    if (!contentKindForType(essence, contentKind) || attachment) {
        if (status < 400 && !(m_popupSandbox & Content::kSandboxDownloads) && contentDownload(downloadFromResponse(m_loader, url, headers))) {
            m_loader.cancel();
            m_loading = false;
            abandonNavigation(net::NetError::None);
            if (m_scriptOpened && !m_closing && (!m_current || m_current->m_initialWindow)) {
                m_closing = true;
                scheduleScriptAction(ScriptAction::Close);
            }
            return;
        }
        net::Url target = url.clone();
        m_loader.cancel();
        Vector<char> message;
        appendText(message, "Matterhorn cannot display files of type ");
        if (essence.isEmpty())
            appendText(message, "application/octet-stream");
        else
            appendText(message, essence);
        message.push('.');
        loadGenerated(target, "Unsupported file", StringView(message.data(), message.size()));
        return;
    }
    enforceOpenerPolicy(url, headers);
    if (m_popupSandbox && m_navigationOpenerPolicy != net::OpenerPolicy::UnsafeNone) {
        m_loader.cancel();
        if (m_current)
            m_current->unload();
        replaceBrowsingContext();
        loadGenerated(url, "Page unavailable", "The document's opener policy is incompatible with its inherited sandbox.");
        return;
    }
    m_modeChanged = false;
    m_pending = createContent(url);
    m_pending->m_openerPolicy = m_navigationOpenerPolicy;
    m_pending->setReferrer(m_loader.requestReferrer());
    m_pending->setReferrerPolicy(headers.get("referrer-policy"));
    m_pending->setInsecureRequestPolicy(headers);
    m_pending->setLastModified(headers.get("last-modified"));
    m_pending->setServerTiming(headers);
    m_pending->setPermissionsPolicy(headers);
    if (url.scheme() == "blob") {
        const auto& origin = m_loader.responseOrigin();
        m_pending->setOriginOverride(origin);
        m_pending->m_opaqueOrigin = (m_popupSandbox & Content::kSandboxOrigin) || (origin.scheme() != "http" && origin.scheme() != "https");
    }
    m_pending->m_sandboxFlags |= Content::responseSandboxFlags(headers);
    if (m_pending->m_sandboxFlags & Content::kSandboxOrigin) {
        m_pending->m_opaqueOrigin = true;
        net::Url origin;
        net::Url::parse("about:blank", nullptr, origin);
        m_pending->setOriginOverride(origin);
    }
    adoptHistory(*m_pending);
    m_navigationTiming.responseStart = platform::monotonicMicroseconds();
    m_navigationTiming.fetchStart = m_loader.timing().fetchStart;
    m_navigationTiming.requestStart = m_loader.timing().requestStart;
    m_navigationTiming.protocol = m_loader.lastHopProtocol();
    m_pending->setNavigationTiming(m_navigationTiming);
    StringView charset = parsed ? mime.parameter("charset") : StringView();
    m_pendingImage = contentKind == ContentKind::Image;
    m_pending->m_miniAppBridge = status >= 200 && status < 300 && contentKind == ContentKind::Html
        && !m_pending->m_opaqueOrigin && m_miniAppOrigin.isValid()
        && net::isSameOrigin(m_miniAppOrigin, url);
    const bool reuseWindow = !m_navigationGroupSwitch && m_current && m_current->m_initialWindow && m_current->m_script
        && !m_current->m_opaqueOrigin && !m_pending->m_opaqueOrigin && m_runtime
        && net::isSameOrigin(m_current->scriptOriginUrl(), m_pending->scriptOriginUrl());
    if (!reuseWindow && m_current)
        m_current->unload();
    if (m_navigationGroupSwitch)
        replaceBrowsingContext();
    if (!m_pending->begin(contentKind, charset, contentKind == ContentKind::Html ? StringView() : essence, reuseWindow ? m_current : nullptr)) {
        m_loader.cancel();
        discardPending();
        loadGenerated(url, "Page unavailable", StringView::fromCString(net::describeNetError(net::NetError::OutOfMemory)));
        return;
    }
    if (m_pending->m_initialWindowContent == m_current)
        m_current = nullptr;
    if (m_current)
        m_current->unload();
    m_pendingEntered = true;
}

void Page::onResourceData(const u8* data, usize length)
{
    Content* content = m_pending ? m_pending : m_currentReceiving ? m_current : nullptr;
    if (content && !content->append(data, length)) {
        net::Url url = content->url().clone();
        m_loader.cancel();
        m_currentReceiving = false;
        discardPending();
        loadGenerated(url, "Page unavailable", StringView::fromCString(net::describeNetError(net::NetError::OutOfMemory)));
    }
}

void Page::onResourceFinished(net::NetError error)
{
    platform::trace::event("nav.response_end", m_traceNavigation, "result=%s", net::describeNetError(error));
    if (error == net::NetError::Aborted)
        return;
    if (m_pending) {
        m_pendingError = error;
        m_pending->finishNavigationTiming(m_loader.timing());
        if (m_pendingImage)
            m_pending->finishImage(error == net::NetError::None);
        else
            m_pending->finish();
        return;
    }
    if (m_currentReceiving) {
        m_pendingError = error;
        m_current->finishNavigationTiming(m_loader.timing());
        m_current->finish();
        return;
    }
    if (error == net::NetError::None)
        return;
    bool hstsRequired = m_network.hsts && m_network.hsts->shouldUpgrade(m_pendingUrl.hostname(), platform::wallClockSeconds());
    if (m_httpsUpgradeFallback && !hstsRequired && m_pendingUrl.scheme() == StringView("https") && error == net::NetError::ConnectionFailed) {
        Vector<char> composed;
        StringView href = m_pendingUrl.href();
        appendText(composed, "http://");
        appendText(composed, href.substring(8));
        net::Url fallback;
        if (net::Url::parse(StringView(composed.data(), composed.size()), nullptr, fallback)) {
            startNavigation(fallback, m_pendingKind, m_pendingHistoryIndex, true, false);
            return;
        }
    }
    net::Url url = m_loader.url().isValid() ? m_loader.url().clone() : m_pendingUrl.clone();
    m_pendingError = error;
    loadGenerated(url, "Page unavailable", StringView::fromCString(net::describeNetError(error)));
}

void Page::loadGenerated(const net::Url& url, StringView title, StringView message)
{
    discardPending();
    m_pending = createContent(url);
    const bool home = url.href() == "about:home" || url.href() == "about:matterhorn";
    if (home || !title.isEmpty()) {
        m_pending->m_runtime = nullptr;
        m_pending->m_desktopLayout = false;
    }
    if (title.isEmpty() && url.scheme() == "about" && url.pathname() == "blank" && m_pendingSource) {
        m_pending->m_openerPolicy = m_navigationOpenerPolicy;
        m_pending->inheritWindow(m_pendingSource, m_popupSandbox);
    } else {
        m_pending->m_opaqueOrigin = true;
        net::Url origin;
        net::Url::parse("about:blank", nullptr, origin);
        m_pending->setOriginOverride(origin);
    }
    adoptHistory(*m_pending);
    Vector<char> html;
    if (!title.isEmpty()) {
        appendText(html, "<!DOCTYPE html><meta name=viewport content=\"width=device-width,initial-scale=1\"><meta name=\"color-scheme\" content=\"light dark\"><title>");
        appendEscaped(html, title);
        appendText(html, "</title><style>"
                         "body{font-family:system-ui,Roboto,sans-serif;margin:0;padding:84px 20px 180px;background:#f5f6fa;color:#16181d}"
                         ".card{max-width:520px;margin:0 auto;background:#ffffff;border:1px solid #e2e6ef;border-radius:24px;padding:26px}"
                         "h2{margin:0 0 10px;font-size:21px;font-weight:700;color:#111318}"
                         ".msg{margin:0 0 12px;line-height:1.5;color:#555d6b}"
                         ".url{margin:0 0 20px;font-size:13px;color:#7b8494;word-wrap:break-word}"
                         ".btn{display:inline-block;padding:11px 22px;background:#16181d;color:#ffffff;text-decoration:none;border-radius:999px;font-weight:700;font-size:14px}"
                         "@media (prefers-color-scheme: dark){"
                         "body{background:#0b0d12;color:#f2f4f8}"
                         ".card{background:#121620;border-color:#232938}"
                         "h2{color:#ffffff}"
                         ".msg{color:#9aa3b2}"
                         ".url{color:#687285}"
                         ".btn{background:#ffffff;color:#0b0d12}"
                         "}</style><body><div class=\"card\"><h2>");
        appendEscaped(html, title);
        appendText(html, "</h2><p class=\"msg\">");
        appendEscaped(html, message);
        appendText(html, "</p><p class=\"url\">");
        appendEscaped(html, url.href());
        appendText(html, "</p><a class=\"btn\" href=\"");
        appendEscaped(html, url.href());
        appendText(html, "\">Повторить</a></div></body>");
    } else if (home) {
        appendText(html,
            "<!DOCTYPE html><html lang=\"ru\"><head><meta charset=\"utf-8\">"
            "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">"
            "<title>Главная</title>"
            "<style>"
            "*{box-sizing:border-box}"
            "body{margin:0;padding:32px 16px 120px;font-family:system-ui,Roboto,sans-serif;background:#000;color:#f5f7fa}"
            ".grid{display:grid;grid-template-columns:repeat(2,1fr);gap:12px;max-width:560px;margin:0 auto}"
            ".card{display:block;padding:18px;border-radius:20px;background:#10141d;color:#fff;text-decoration:none;font-weight:600}"
            "</style></head><body><div class=\"grid\">"
            "<a class=\"card\" href=\"https://duckduckgo.com\">Поиск</a>"
            "<a class=\"card\" href=\"https://ru.m.wikipedia.org\">Википедия</a>"
            "<a class=\"card\" href=\"https://habr.com\">Habr</a>"
            "<a class=\"card\" href=\"https://github.com\">GitHub</a>"
            "</div></body></html>");
    }
    m_pending->begin(ContentKind::Html, "utf-8");
    m_pending->append(reinterpret_cast<const u8*>(html.data()), html.size());
    m_pending->finish();
}

void Page::contentReady(Content& content)
{
    if (&content == m_pending) {
        commit();
        finishCommitted();
    } else if (&content == m_current && m_currentReceiving) {
        flush();
        finishCommitted();
    }
}

bool Page::contentShowable(Content& content)
{
    const bool returning = m_released.record.get() == content.m_history.get() && (m_released.scrollX || m_released.scrollY);
    if (&content != m_pending || !m_pendingEntered || returning || restoresScroll(*content.m_history))
        return false;
    commit();
    m_currentReceiving = true;
    return true;
}

void Page::contentInvalidated(Content& content)
{
    if (&content == m_current)
        flush();
}

void Page::traversalFired(void* opaque)
{
    Page& page = *static_cast<Page*>(opaque);
    if (page.m_runtime && page.m_runtime->isRunning()) {
        page.m_traversalTimer = page.m_network.loop.schedule(1, &traversalFired, &page);
        return;
    }
    page.m_traversalTimer = net::TimerId();
    if (page.m_traversals.isEmpty())
        return;
    const auto target = static_cast<usize>(page.m_traversals[0]);
    page.m_traversals.remove(0);
    if (!page.m_traversals.isEmpty())
        page.m_traversalTimer = page.m_network.loop.schedule(0, &traversalFired, &page);
    if (target != page.m_historyIndex)
        page.traverse(target);
}

void Page::scheduleScriptAction(ScriptAction action)
{
    m_scriptAction = action;
    if (!m_scriptTimer.isValid())
        m_scriptTimer = m_network.loop.schedule(0, &scriptActionFired, this);
}

void Page::scriptActionFired(void* opaque)
{
    Page& page = *static_cast<Page*>(opaque);
    page.m_scriptTimer = net::TimerId();
    if (page.m_runtime && page.m_runtime->isRunning()) {
        page.m_scriptTimer = page.m_network.loop.schedule(1, &scriptActionFired, &page);
        return;
    }
    ScriptAction action = page.m_scriptAction;
    page.m_scriptAction = ScriptAction::None;
    switch (action) {
    case ScriptAction::Close: {
        if (!page.closeWindow())
            break;
        destroyWindow(page);
        break;
    }
    case ScriptAction::None:
        break;
    case ScriptAction::Navigate: {
        NavigationRequest request = move(page.m_scriptRequest);
        page.startNavigation(request.url, NavigationKind::Normal, 0, request.userActivated, false, &request);
        break;
    }
    case ScriptAction::Reload:
        page.reload();
        break;
    case ScriptAction::ReleaseMemory: {
        page.releaseForMemory("script heap limit");
        break;
    }
    }
}

void Page::restPausedMedia()
{
    if (m_current && m_current->playsMedia())
        m_current->restPausedMedia();
}

void Page::releaseForMemory(const char* reason)
{
    platform::SystemMemory memory;
    platform::readSystemMemory(memory);
    platform::trace::notice("Matterhorn closed a page for lack of memory: %s, available %u of %u MB, own %u MB, scripts %u MB, windows %u",
        reason, static_cast<unsigned>(memory.available >> 20), static_cast<unsigned>(memory.total >> 20), static_cast<unsigned>(memory.used >> 20),
        m_runtime ? static_cast<unsigned>(js::heapSize(m_runtime->raw()) >> 20) : 0u, static_cast<unsigned>(m_windows->pages.size()));
    for (auto* window : m_windows->pages)
        window->releaseDocument();
    if (m_runtime)
        m_runtime->recoverFromExhaustion();
}

void Page::releaseDocument()
{
    leaveReader();
    Content* content = m_pending ? m_pending : m_current;
    if (!content || !content->runsScripts())
        return;
    m_loader.cancel();
    if (content == m_current && m_historyIndex < m_history.size()) {
        m_released = {};
        content->saveHistoryScroll();
        content->collectTypedFields(m_released.fields);
        m_released.record = m_history[m_historyIndex].page;
        m_released.scrollX = m_released.record->scrollX;
        m_released.scrollY = m_released.record->scrollY;
        m_pendingKind = NavigationKind::Reload;
        m_pendingHistoryIndex = m_historyIndex;
    }
    platform::trace::event("page.released", m_traceNavigation, "doc=%u", content->documentId());
    const net::Url url = content->url().clone();
    m_pendingError = net::NetError::OutOfMemory;
    loadGenerated(url, "Page unavailable", "This page used too much memory and was stopped.");
}

void Page::contentCancelNavigation(Content& content)
{
    m_loader.cancel();
    m_network.loop.cancel(m_scriptTimer);
    m_scriptTimer = {};
    m_scriptAction = ScriptAction::None;
    m_scriptRequest = {};
    const bool aborted = m_loading && &content == m_current && !m_currentReceiving;
    m_loading = false;
    if (m_pending && m_pending != &content)
        discardPending();
    if (aborted)
        abandonNavigation(net::NetError::Aborted);
}

usize Page::contentHistoryLength(const Content& content) const
{
    if (m_pendingEntered && !m_pendingRecorded && m_pending == &content && m_pendingKind == NavigationKind::Normal && !m_pendingReplace)
        return m_history.isEmpty() ? 1 : m_historyIndex + 2;
    return m_history.isEmpty() ? 1 : m_history.size();
}

void Page::contentNavigate(Content& content, NavigationRequest&& request)
{
    if ((&content != m_current && &content != m_pending) || request.url.scheme() == "data")
        return;
    if (&content == activeContent() && !request.post && isFragmentNavigation(content.url(), request.url)) {
        content.navigateToFragment(request.url, request.replace);
        return;
    }
    if (!request.post && request.url.href() == content.url().href() && request.initiator.isValid() && net::isSameOrigin(request.initiator, content.scriptOriginUrl()))
        request.replace = true;
    if (m_covered) {
        request.initiator = net::Url();
        request.referrer = net::Url();
        request.replace = false;
        request.source = m_covered->source();
    }
    m_scriptRequest = move(request);
    scheduleScriptAction(ScriptAction::Navigate);
}

void Page::contentReload(Content& content)
{
    if (&content == m_current || &content == m_pending)
        scheduleScriptAction(ScriptAction::Reload);
}

void Page::contentTraverse(Content& content, i32 delta)
{
    if (&content != activeContent())
        return;
    if (!delta) {
        contentReload(content);
        return;
    }
    const i64 base = m_traversals.isEmpty() ? static_cast<i64>(m_historyIndex) : m_traversals.last();
    const i64 target = base + delta;
    if (target < 0 || static_cast<u64>(target) >= m_history.size())
        return;
    m_traversals.push(static_cast<i32>(target));
    if (!m_traversalTimer.isValid())
        m_traversalTimer = m_network.loop.schedule(0, &traversalFired, this);
}

void Page::contentAddHistory(Content& content, const Ref<HistoryRecord>& record, bool replace)
{
    if (&content != activeContent() || m_covered)
        return;
    if (&content == m_pending)
        enterPendingHistory();
    saveScrollPosition();
    addHistoryStep(record, content.m_history, replace || content.m_initialWindow);
}

void Page::contentAddFrameHistory(Content& root, const Ref<HistoryRecord>& record, const Ref<HistoryRecord>& previous, bool replace)
{
    if (&root != activeContent())
        return;
    if (&root == m_pending)
        enterPendingHistory();
    saveScrollPosition();
    addHistoryStep(record, previous, replace);
    m_client.pageContentChanged();
}

void Page::contentFrameRemoved(Content& root, u32 frameId)
{
    if (&root != activeContent())
        return;
    for (auto& step : m_history) {
        for (usize index = step.frames.size(); index; --index) {
            if (step.frames[index - 1]->frameId == frameId)
                step.frames.remove(index - 1);
        }
    }
    mergeHistorySteps();
}

void Page::contentLoadComplete(Content& content)
{
    if (&content != m_current)
        return;
    flush();
    restoreScrollPosition(true);
}

void Page::contentReplaceDocument(Content& content, StringView markup)
{
    if (&content != m_current)
        return;
    m_loader.cancel();
    discardPending();
    m_currentReceiving = false;
    m_pendingKind = NavigationKind::Normal;
    m_pendingReplace = true;
    m_pendingError = net::NetError::None;
    m_navigationGroupSwitch = false;
    m_loading = true;
    m_client.pageNavigationStarted(content.url());
    m_pending = createContent(content.url());
    m_pending->m_sandboxFlags = content.m_sandboxFlags;
    m_pending->m_openerPolicy = content.m_openerPolicy;
    m_pending->m_opaqueOrigin = content.m_opaqueOrigin;
    m_pending->m_opaqueOriginId = content.m_opaqueOriginId;
    m_pending->m_frameBase = content.m_frameBase.clone();
    m_pending->m_documentReferrerPolicy = content.m_documentReferrerPolicy;
    m_pending->setOriginOverride(content.scriptOriginUrl());
    m_pending->m_history->source = content.m_history->source;
    m_pending->setReferrer(content.scriptReferrer());
    content.unload();
    if (!m_pending->begin(ContentKind::Html, "utf-8")) {
        const net::Url url = content.url().clone();
        loadGenerated(url, "Page unavailable", StringView::fromCString(net::describeNetError(net::NetError::OutOfMemory)));
        return;
    }
    m_pendingEntered = true;
    m_pending->append(reinterpret_cast<const u8*>(markup.data()), markup.length());
    m_pending->finish();
}

void Page::contentScroll(Content& content, float x, float y)
{
    if (&content == m_current) {
        m_restoringScroll = false;
        if (m_windows->focusedContext == m_contextId) m_client.pageScrollRequested(x, y);
        else content.setScrollPosition(x, y);
    }
}

void Page::contentZoom(Content& content, const TouchZoom& zoom)
{
    if (&content == m_current)
        m_client.pageZoomRequested(zoom);
}

bool Page::contentPan(Content& content, const PanGesture& gesture)
{
    return &content == m_current && m_windows->focusedContext == m_contextId && m_client.pagePanStarted(gesture);
}

void Page::contentPanMoved(Content& content, u64 scroller, float x, float y)
{
    if (&content == m_current)
        m_client.pagePanMoved(scroller, x, y);
}

bool Page::contentDialog(Content& content, script::DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result)
{
    if (&content != m_current && &content != m_pending)
        return false;
    return m_client.pageDialog(kind, message, defaultValue, result);
}

void Page::contentTextInput(Content& content, TextInputState&& state)
{
    if (&content == m_current && m_windows->focusedContext == m_contextId)
        m_client.pageTextInput(move(state));
}

void Page::contentChoices(ChoiceList&& list)
{
    if (m_current && m_current->documentId() == list.documentId)
        m_client.pageChoices(move(list));
}

void Page::contentChooseFiles(FileRequest&& request)
{
    if (m_current && m_current->documentId() == request.documentId)
        m_client.pageChooseFiles(move(request));
}

void Page::commit()
{
    platform::trace::Scope timing("page.commit", m_traceNavigation, {}, true);
    platform::trace::event("page.document", m_traceNavigation, "doc=%u", m_pending ? m_pending->documentId() : 0);
    enterPendingHistory();
    Content* content = m_pending;
    m_pending = nullptr;
    m_pendingRecorded = false;
    m_pendingEntered = false;
    m_pendingImage = false;
    content->layout(m_screen);
    if (m_current) {
        if (m_current->wantsFullscreen())
            m_client.pageFullscreenRequested(false);
        m_current->unload();
        if (m_current->m_frameId == content->m_frameId)
            m_current->releaseWindow();
        m_client.pageTextInput(TextInputState {});
        destroyAt(m_current);
        memory::deallocate(Pool::Base, m_current, sizeof(Content));
        if (m_runtime)
            m_runtime->collectClosedPages();
    }
    m_current = content;
    HistoryRecord& record = *content->m_history;
    if (content->runsScripts() && m_released.record.get() == &record) {
        record.scrollX = m_released.scrollX;
        record.scrollY = m_released.scrollY;
        content->setTypedFields(move(m_released.fields));
        m_released = {};
    }
    m_restoringScroll = restoresScroll(record);
    m_restoreX = record.scrollX;
    m_restoreY = record.scrollY;
    m_pendingReplace = false;
    m_pendingBody = Vector<u8>();
    ++m_generation;
    m_client.pageContentChanged();
}

void Page::finishCommitted()
{
    m_loading = false;
    m_currentReceiving = false;
    const Content* content = m_current;
    if (m_restoringScroll)
        restoreScrollPosition(content->m_windowLoaded);
    else if (content->scrollX() || content->scrollY())
        contentScroll(*m_current, content->scrollX(), content->scrollY());
    else if (hasFragment(content->url()))
        m_current->followFragment(false);
    m_client.pageNavigationFinished(m_pendingError);
}

}
