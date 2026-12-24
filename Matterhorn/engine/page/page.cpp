#include "page/page.h"
#include "net/cors.h"
#include "dom/xml.h"

#include "net/mime_type.h"
#include "net/hsts.h"
#include "platform/clock.h"
#include "platform/trace.h"

namespace mh::page {

namespace {

enum class ResponseKind : u8 {
    Html,
    Xml,
    Text,
    Image,
    Unsupported,
};

ResponseKind classify(StringView essence)
{
    if (essence.isEmpty() || essence == StringView("text/html"))
        return ResponseKind::Html;
    if (dom::isXmlMimeType(essence))
        return ResponseKind::Xml;
    if (essence == "image/png" || essence == "image/apng" || essence == "image/jpeg" ||
        essence == "image/gif" || essence == "image/webp")
        return ResponseKind::Image;
    if (essence.startsWith("text/") || essence == StringView("application/json") || essence == StringView("application/javascript") || essence == StringView("application/xml") || essence == StringView("application/ecmascript") || essence.endsWith("+json") || essence.endsWith("+xml"))
        return ResponseKind::Text;
    return ResponseKind::Unsupported;
}

bool isNavigableScheme(StringView scheme)
{
    return scheme == StringView("http") || scheme == StringView("https") || scheme == StringView("data") || scheme == StringView("about");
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

u8 hexValue(char c)
{
    if (isAsciiDigit(c))
        return static_cast<u8>(c - '0');
    char lower = static_cast<char>(c | 0x20);
    if (lower >= 'a' && lower <= 'f')
        return static_cast<u8>(lower - 'a' + 10);
    return 0xff;
}

void percentDecode(StringView text, Vector<char>& output)
{
    for (usize index = 0; index < text.length(); ++index) {
        if (text[index] == '%' && index + 2 < text.length()) {
            u8 high = hexValue(text[index + 1]);
            u8 low = hexValue(text[index + 2]);
            if (high != 0xff && low != 0xff) {
                output.push(static_cast<char>((high << 4) | low));
                index += 2;
                continue;
            }
        }
        output.push(text[index]);
    }
}

StringView fragmentOf(const net::Url& url)
{
    StringView hash = url.hash();
    return hash.startsWith("#") ? hash.substring(1) : hash;
}

bool hasFragment(const net::Url& url)
{
    return !url.hash().isEmpty();
}

constexpr StringView kSearchPrefix = "https://html.duckduckgo.com/html/?q=";

}

Page::Page(net::NetworkContext& network, text::FontContext& fonts, PageClient& client, script::ScriptRuntime* runtime, bool compositeFixed)
    : m_network(network)
    , m_fonts(fonts)
    , m_client(client)
    , m_runtime(runtime)
    , m_compositeFixed(compositeFixed)
    , m_loader(network, *this)
{
}

Page::~Page()
{
    for (auto* window : m_windows) {
        destroyAt(window);
        memory::deallocate(Pool::Base, window, sizeof(Page));
    }
    m_network.loop.cancel(m_scriptTimer);
    m_loader.cancel();
    discardPending(false);
    if (m_current) {
        destroyAt(m_current);
        memory::deallocate(Pool::Base, m_current, sizeof(Content));
    }
}

Content* Page::createContent(const net::Url& url)
{
    ContentClient& client = *this;
    auto* content = constructAt<Content>(memory::allocate(Pool::Base, sizeof(Content)), m_network, m_fonts, client, m_runtime, url.clone(), m_screen, m_owner->m_nextDocumentId++, m_compositeFixed);
    content->m_sandboxFlags = m_popupSandbox;
    content->m_opaqueOrigin = (m_popupSandbox & Content::kSandboxOrigin) || (url.scheme() != "http" && url.scheme() != "https");
    if (content->m_opaqueOrigin) {
        net::Url origin;
        net::Url::parse("about:blank", nullptr, origin);
        content->setOriginOverride(origin);
    }
    content->m_frameId = m_contextId;
    content->setVisible(m_visible, false);
    return content;
}

u32 Page::contentAllocateContext()
{
    return m_owner->m_nextContextId ? m_owner->m_nextContextId++ : 0;
}

Page* Page::windowPage(u32 id) const
{
    if (m_owner->m_contextId == id)
        return m_owner;
    for (auto* page : m_owner->m_windows) {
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
        auto* active = page->m_pendingEntered && page->m_pending ? page->m_pending : page->m_current ? page->m_current : page->m_pending;
        return active ? active->contextInTree(id, true) : nullptr;
    };
    if (auto* content = find(m_owner))
        return content;
    for (auto* page : m_owner->m_windows) {
        if (auto* content = find(page))
            return content;
    }
    return nullptr;
}

u32 Page::contentNamedWindow(StringView name) const
{
    auto find = [&](Page* page) {
        auto* content = page->m_current ? page->m_current : page->m_pending;
        return !page->m_closed && !page->m_closing && page->m_group == m_group && content ? content->namedContextInTree(name) : ~0u;
    };
    if (auto id = find(m_owner); id != ~0u)
        return id;
    for (auto* page : m_owner->m_windows) {
        if (auto id = find(page); id != ~0u)
            return id;
    }
    return ~0u;
}

bool Page::contentOpenWindow(Content& source, StringView name, const net::Url* url, u32& id, bool create, bool noopener, StringView policy)
{
    auto* page = create ? nullptr : windowPage(id);
    if (create) {
        id = contentAllocateContext();
        if (!id)
            return false;
        page = constructAt<Page>(memory::allocate(Pool::Base, sizeof(Page)), m_network, m_fonts, m_client, m_runtime, m_compositeFixed);
        page->m_owner = m_owner;
        page->m_group = noopener ? id : m_group;
        page->m_contextId = id;
        page->m_scriptOpened = true;
        page->m_opener = noopener ? ~0u : source.m_frameId;
        page->m_popupSandbox = source.m_sandboxFlags & Content::kSandboxPropagate ? source.m_sandboxFlags : 0;
        page->m_screen = m_screen;
        if (!name.equalsIgnoringAsciiCase("_blank"))
            page->m_name.append(name.data(), name.length());
        m_owner->m_windows.push(page);
        net::Url blank;
        net::Url::parse("about:blank", nullptr, blank);
        page->m_pending = page->createContent(blank);
        page->m_pending->inheritWindow(source, page->m_popupSandbox);
        page->m_pending->m_initialWindow = true;
        page->m_pending->begin(ContentKind::Html, "UTF-8");
        page->m_pending->finish();
        if (page->m_current && page->m_current->m_script) {
            page->m_current->m_contentLoaded = true;
            page->m_current->m_windowLoaded = true;
            page->m_current->m_script->dispatchWindowEvent("DOMContentLoaded");
            page->m_current->m_script->dispatchWindowEvent("load");
        }
        m_owner->m_focusedContext = id;
        m_client.pageFocus(*page);
    }
    if (!page || page->m_closed || (!create && page->m_group != m_group))
        return false;
    if (url && (!create || url->href() != "about:blank")) {
        NavigationRequest request;
        request.url = url->clone();
        request.initiator = source.scriptOriginUrl().clone();
        request.referrer = source.m_url.clone();
        request.referrerPolicy = net::parseReferrerPolicy(policy, source.m_documentReferrerPolicy);
        page->contentNavigate(*page->m_current, move(request));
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
        m_owner->m_focusedContext = id;
        m_client.pageFocus(*page);
    }
}

bool Page::closeWindow()
{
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
    if (m_owner->m_focusedContext == m_contextId) {
        auto* target = focus && !focus->m_closed ? focus : m_owner;
        m_owner->m_focusedContext = target->m_contextId;
        m_client.pageFocus(*target);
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
    if (entered && restoreVisibility && m_current)
        m_current->setVisible(m_visible);
}

void Page::setScreen(const Screen& screen)
{
    if (screen.width == m_screen.width && screen.height == m_screen.height && screen.pixelRatio == m_screen.pixelRatio && screen.darkColorScheme == m_screen.darkColorScheme)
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
    m_loader.cancel();
    discardPending();
    m_loading = false;
    m_client.pageNavigationFinished(net::NetError::Aborted);
}

void Page::purgeSvgCache()
{
    for (auto* window : m_windows)
        window->purgeSvgCache();
    if (m_current)
        m_current->purgeSvgCache();
    if (m_pending)
        m_pending->purgeSvgCache();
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
    m_pendingUrl = net::Url();
    if (m_current) {
        m_client.pageTextInput(TextInputState {});
        destroyAt(m_current);
        memory::deallocate(Pool::Base, m_current, sizeof(Content));
        m_current = nullptr;
    }
    m_history.clear();
    m_historyIndex = 0;
    ++m_generation;
}

void Page::reload()
{
    if (m_history.isEmpty())
        return;
    startNavigation(m_history[m_historyIndex].url, NavigationKind::Reload, m_historyIndex, true, false);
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
    const HistoryEntry& entry = m_history[index];
    if (m_current && entry.documentId == m_current->documentId()) {
        m_loader.cancel();
        discardPending();
        if (m_loading) {
            m_loading = false;
            m_client.pageNavigationFinished(net::NetError::Aborted);
        }
        bool hashChanged = entry.url.hash() != m_current->url().hash();
        m_current->replaceUrl(entry.url.clone());
        m_historyIndex = index;
        m_client.pageContentChanged();
        if (hasFragment(entry.url))
            scrollToFragment(*m_current, fragmentOf(entry.url));
        m_current->dispatchHistoryEvents(true, hashChanged);
        return true;
    }
    return startNavigation(entry.url, NavigationKind::History, index, true, false);
}

void Page::setScrollPosition(float x, float y)
{
    if (m_current)
        m_current->setScrollPosition(x, y);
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
}

bool Page::flush()
{
    if (!m_current || !m_current->needsUpdate())
        return false;
    if (!m_current->update())
        return false;
    ++m_generation;
    m_client.pageContentChanged();
    return true;
}

void Page::dialogKey(StringView key)
{
    if (m_current)
        m_current->dialogKey(key);
}

void Page::editTextInput(u32 documentId, u32 session, u32 revision, StringView value, u32 start, u32 end, bool finish, bool submit)
{
    if (m_current && m_current->documentId() == documentId)
        m_current->editTextInput(session, revision, value, start, end, finish, submit);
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
        return true;
    if (!context.isEmpty() && !context.equalsIgnoringAsciiCase("_self") && !context.equalsIgnoringAsciiCase("_parent")
        && !context.equalsIgnoringAsciiCase("_top"))
        return m_current->navigateLinkTarget(context, target);
    return startNavigation(target, NavigationKind::Normal, 0, true, false);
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
    bool post = request && request->post;
    bool replace = (request && request->replace) || (m_current && m_current->m_initialWindow);
    m_network.loop.cancel(m_scriptTimer);
    m_scriptTimer = net::TimerId();
    m_scriptAction = ScriptAction::None;
    if (!post && kind != NavigationKind::Reload && m_current && hasFragment(url) && url.withoutFragment() == m_current->url().withoutFragment())
        return navigateWithinDocument(url, kind, historyIndex, replace);
    if (m_current && !m_current->prepareToUnload())
        return false;
    m_loader.cancel();
    discardPending();
    m_pendingBody.clear();
    m_pendingHeaders.clear();
    m_pendingReplace = replace;
    m_navigationOpenerPolicy = m_current ? m_current->m_openerPolicy : net::OpenerPolicy::UnsafeNone;
    m_navigationOpenerOrigin = m_current ? m_current->scriptOriginUrl().clone() : net::Url();
    m_navigationOpenerOpaque = !m_current || m_current->m_opaqueOrigin;
    m_navigationInitialBlank = m_current && m_current->m_initialWindow;
    m_navigationGroupSwitch = false;
    m_pendingUrl = url.clone();
    m_pendingKind = kind;
    m_pendingHistoryIndex = historyIndex;
    m_pendingError = net::NetError::None;
    m_traceNavigation = platform::trace::beginNavigation(url.hostname(), url.pathname());
    m_navigationTiming = net::NavigationTiming {};
    m_navigationTiming.type = kind == NavigationKind::Reload ? 1 : kind == NavigationKind::History ? 2 : 0;
    m_httpsUpgradeFallback = typed;
    m_loading = true;
    m_client.pageNavigationStarted(url);
    if (url.scheme() == StringView("about")) {
        loadGenerated(url, StringView(), StringView());
        return true;
    }
    net::LoadOptions options;
    options.traceNavigation = m_traceNavigation;
    options.topLevelNavigation = true;
    options.userActivated = userActivated;
    options.siteForCookies = &url;
    if (kind == NavigationKind::Reload)
        options.cacheMode = net::CacheMode::NoCache;
    else if (kind == NavigationKind::History)
        options.cacheMode = net::CacheMode::ForceCache;
    if (!typed && kind == NavigationKind::Normal && m_current) {
        options.initiator = request && request->initiator.isValid() ? &request->initiator : &m_current->url();
        options.referrer = request && request->referrer.isValid() ? &request->referrer : &m_current->url();
        if (request)
            options.referrerPolicy = request->referrerPolicy;
    }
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

bool Page::navigateWithinDocument(const net::Url& url, NavigationKind kind, usize historyIndex, bool replace)
{
    m_loader.cancel();
    discardPending();
    if (m_loading) {
        m_loading = false;
        m_client.pageNavigationFinished(net::NetError::Aborted);
    }
    bool hashChanged = url.hash() != m_current->url().hash();
    m_current->replaceUrl(url.clone());
    if (kind == NavigationKind::History)
        m_historyIndex = historyIndex;
    else
        recordHistory(url, m_current->documentId(), replace);
    m_client.pageContentChanged();
    scrollToFragment(*m_current, fragmentOf(url));
    m_current->dispatchHistoryEvents(true, hashChanged);
    return true;
}

void Page::recordHistory(const net::Url& url, u32 documentId, bool replace)
{
    if (replace && !m_history.isEmpty()) {
        m_history[m_historyIndex].url = url.clone();
        m_history[m_historyIndex].documentId = documentId;
        return;
    }
    if (!m_history.isEmpty()) {
        while (m_history.size() > m_historyIndex + 1)
            m_history.pop();
    }
    if (m_history.size() >= kMaximumHistory)
        m_history.remove(0);
    m_history.push(HistoryEntry { url.clone(), documentId });
    m_historyIndex = m_history.size() - 1;
}

bool Page::scrollToFragment(const Content& content, StringView fragment)
{
    Vector<char> decoded;
    percentDecode(fragment, decoded);
    StringView name(decoded.data(), decoded.size());
    float x = 0;
    float y = 0;
    if (name.isEmpty() || name.equalsIgnoringAsciiCase("top")) {
        m_client.pageScrollRequested(0, 0);
        return true;
    }
    if (!content.fragmentPosition(name, x, y) && !content.fragmentPosition(fragment, x, y))
        return false;
    m_client.pageScrollRequested(x, y);
    return true;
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
    if (m_owner->m_focusedContext == previous)
        m_owner->m_focusedContext = m_contextId;
    if (m_pending)
        m_pending->m_frameId = m_contextId;
}

void Page::onResourceRedirect(const net::Url& url, u16)
{
    enforceOpenerPolicy(m_pendingUrl, m_loader.responseHeaders());
    platform::trace::event("nav.redirect", m_traceNavigation, "host=%.*s path=%.*s", static_cast<int>(url.hostname().length()), url.hostname().data(), static_cast<int>(url.pathname().length()), url.pathname().data());
    ++m_navigationTiming.redirects;
    m_pendingUrl = url.clone();
    m_httpsUpgradeFallback = false;
    m_client.pageNavigationStarted(url);
}

void Page::onResourceResponse(const net::Url& url, u16 status, const net::HeaderList& headers)
{
    if (status == 204 || status == 205) {
        m_loader.cancel();
        m_loading = false;
        m_client.pageNavigationFinished(net::NetError::None);
        return;
    }
    net::MimeType mime;
    StringView typeHeader = headers.get("content-type");
    bool parsed = !typeHeader.isEmpty() && net::MimeType::parse(typeHeader, mime);
    StringView essence = parsed ? mime.essence() : StringView();
    StringView disposition = headers.get("content-disposition").trimmedAsciiWhitespace();
    ResponseKind kind = classify(essence);
    if (disposition.length() >= 10 && disposition.substring(0, 10).equalsIgnoringAsciiCase("attachment"))
        kind = ResponseKind::Unsupported;
    if (kind == ResponseKind::Unsupported) {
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
    m_pending = createContent(url);
    m_pending->m_openerPolicy = m_navigationOpenerPolicy;
    m_pending->setReferrer(m_loader.requestReferrer());
    m_pending->setReferrerPolicy(headers.get("referrer-policy"));
    m_pending->setLastModified(headers.get("last-modified"));
    m_pending->setServerTiming(headers);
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
    m_navigationTiming.responseStart = platform::monotonicMicroseconds();
    m_pending->setNavigationTiming(m_navigationTiming);
    StringView charset = parsed ? mime.parameter("charset") : StringView();
    const auto contentKind = kind == ResponseKind::Html ? ContentKind::Html
        : kind == ResponseKind::Xml ? ContentKind::Xml : kind == ResponseKind::Image ? ContentKind::Image : ContentKind::Text;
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
    if (!m_pending->begin(contentKind, charset, kind == ResponseKind::Xml ? essence : StringView(), reuseWindow ? m_current : nullptr)) {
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
    if (m_pending && !m_pending->append(data, length)) {
        net::Url url = m_pending->url().clone();
        m_loader.cancel();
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
        m_pending->finishNavigationTiming();
        if (m_pendingImage)
            m_pending->finishImage(error == net::NetError::None);
        else
            m_pending->finish();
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
    loadGenerated(url, "Page unavailable", StringView::fromCString(net::describeNetError(error)));
}

void Page::loadGenerated(const net::Url& url, StringView title, StringView message)
{
    discardPending();
    m_pending = createContent(url);
    const bool home = url.href() == "about:home" || url.href() == "about:matterhorn";
    if (home || !title.isEmpty())
        m_pending->m_runtime = nullptr;
    if (title.isEmpty() && url.href() == "about:blank" && m_current) {
        m_pending->inheritWindow(*m_current, m_popupSandbox);
    } else {
        m_pending->m_opaqueOrigin = true;
        net::Url origin;
        net::Url::parse("about:blank", nullptr, origin);
        m_pending->setOriginOverride(origin);
    }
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
    if (&content == m_pending)
        commit();
}

void Page::contentInvalidated(Content& content)
{
    if (&content == m_current)
        flush();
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
        auto& windows = page.m_owner->m_windows;
        for (usize index = 0; index < windows.size(); ++index) {
            if (windows[index] == &page) {
                windows.remove(index);
                break;
            }
        }
        destroyAt(&page);
        memory::deallocate(Pool::Base, &page, sizeof(Page));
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
    case ScriptAction::Traverse: {
        i64 target = static_cast<i64>(page.m_historyIndex) + page.m_scriptDelta;
        if (page.m_scriptDelta == 0)
            page.reload();
        else if (target >= 0 && static_cast<u64>(target) < page.m_history.size())
            page.traverse(static_cast<usize>(target));
        break;
    }
    }
}

void Page::contentCancelNavigation(Content& content)
{
    m_loader.cancel();
    m_network.loop.cancel(m_scriptTimer);
    m_scriptTimer = {};
    m_scriptAction = ScriptAction::None;
    m_scriptRequest = {};
    m_loading = false;
    if (m_pending && m_pending != &content)
        discardPending();
}

usize Page::contentHistoryLength(const Content& content) const
{
    if (m_pendingEntered && m_pending == &content && m_pendingKind == NavigationKind::Normal && !m_pendingReplace)
        return m_history.isEmpty() ? 1 : m_historyIndex + 2;
    return m_history.isEmpty() ? 1 : m_history.size();
}

void Page::contentNavigate(Content& content, NavigationRequest&& request)
{
    if (&content != m_current && &content != m_pending)
        return;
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
    if (&content != m_current)
        return;
    m_scriptDelta = delta;
    scheduleScriptAction(ScriptAction::Traverse);
}

void Page::contentPushState(Content& content, const net::Url& url, bool replace)
{
    if (&content != m_current)
        return;
    recordHistory(url, content.documentId(), replace);
    m_client.pageContentChanged();
}

void Page::contentScroll(Content& content, float x, float y)
{
    if (&content == m_current) {
        if (m_owner->m_focusedContext == m_contextId) m_client.pageScrollRequested(x, y);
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
    return &content == m_current && m_owner->m_focusedContext == m_contextId && m_client.pagePanStarted(gesture);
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
    if (&content == m_current && m_owner->m_focusedContext == m_contextId)
        m_client.pageTextInput(move(state));
}

void Page::commit()
{
    platform::trace::Scope timing("page.commit", m_traceNavigation, {}, true);
    platform::trace::event("page.document", m_traceNavigation, "doc=%u", m_pending ? m_pending->documentId() : 0);
    Content* content = m_pending;
    m_pending = nullptr;
    m_pendingEntered = false;
    m_pendingImage = false;
    content->layout(m_screen);
    if (m_current) {
        m_current->unload();
        m_client.pageTextInput(TextInputState {});
        destroyAt(m_current);
        memory::deallocate(Pool::Base, m_current, sizeof(Content));
    }
    m_current = content;
    switch (m_pendingKind) {
    case NavigationKind::Normal:
        recordHistory(content->url(), content->documentId(), m_pendingReplace);
        break;
    case NavigationKind::Reload:
    case NavigationKind::History:
        if (m_pendingHistoryIndex < m_history.size()) {
            m_historyIndex = m_pendingHistoryIndex;
            m_history[m_historyIndex] = HistoryEntry { content->url().clone(), content->documentId() };
        } else {
            recordHistory(content->url(), content->documentId(), false);
        }
        break;
    }
    m_pendingReplace = false;
    m_pendingBody = Vector<u8>();
    ++m_generation;
    m_loading = false;
    m_client.pageContentChanged();
    if (hasFragment(content->url()))
        scrollToFragment(*content, fragmentOf(content->url()));
    m_client.pageNavigationFinished(m_pendingError);
}

}
