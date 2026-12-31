#pragma once

#include "paint/painter.h"
#include "paint/svg_document.h"

#include "css/sheet_store.h"
#include "layout/layout_engine.h"
#include "media/media_relay.h"
#include "net/resource_loader.h"
#include "net/opener_policy.h"
#include "page/choice_list.h"
#include "page/file_choice.h"
#include "page/viewport.h"
#include "page/text_input.h"
#include "page/touch_input.h"
#include "page/touch_map.h"
#include "paint/display_list.h"
#include "script/private_storage.h"
#include "script/script_document.h"

namespace mh::text { class GlyphCache; }

namespace mh::page {

class Content;
class Page;

enum class ImageProgress : u8 {
    Unrequested,
    Requested,
    Loaded,
};

struct ImageSource {
    StringView url;
    float density { 1 };
};

struct DocumentOrigin {
    DocumentOrigin clone() const { return { url.clone(), opaqueId, opaque }; }
    bool matches(const net::Url& other, u64 otherId, bool otherOpaque) const
    {
        if (opaque || otherOpaque)
            return opaque && otherOpaque && opaqueId && opaqueId == otherId;
        return net::isSameOrigin(url, other);
    }

    net::Url url;
    u64 opaqueId { 0 };
    bool opaque { false };
};

struct DocumentSource {
    static Ref<DocumentSource> create();
    static void destroy(DocumentSource* source);

    AtomicRefCount refCount { 1 };
    DocumentOrigin origin;
    net::Url base;
    net::Url referrer;
    Vector<char> markup;
    net::ReferrerPolicy referrerPolicy { net::ReferrerPolicy::StrictOriginWhenCrossOrigin };
    bool secure { false };
    bool upgradesInsecure { false };
};

struct NavigationRequest {
    net::Url url;
    net::Url initiator;
    net::Url referrer;
    net::ReferrerPolicy referrerPolicy { net::ReferrerPolicy::StrictOriginWhenCrossOrigin };
    Vector<u8> body;
    Vector<char> contentType;
    bool replace { false };
    bool post { false };
    bool userActivated { false };
    Ref<net::BlobUrlEntry> blob;
    Ref<DocumentSource> source;
};

struct DownloadRequest {
    NavigationRequest request;
    Vector<char> name;
    Vector<char> disposition;
    Vector<char> type;
    i64 size { -1 };
};

DownloadRequest downloadFromResponse(const net::ResourceLoader& loader, const net::Url& url, const net::HeaderList& headers);

struct HistoryRecord {
    static Ref<HistoryRecord> create(u32 frameId, u32 documentId, const net::Url& url);
    static void destroy(HistoryRecord* record);

    AtomicRefCount refCount { 1 };
    u32 frameId { 0 };
    u32 documentId { 0 };
    net::Url url;
    net::Url initiator;
    net::Url referrer;
    net::ReferrerPolicy referrerPolicy { net::ReferrerPolicy::StrictOriginWhenCrossOrigin };
    DocumentOrigin origin;
    Ref<DocumentSource> source;
    Vector<char> title;
    Vector<u8> state;
    bool manualScrollRestoration { false };
    float scrollX { 0 };
    float scrollY { 0 };
};

inline bool isFragmentNavigation(const net::Url& current, const net::Url& target)
{
    return target.href().length() > target.withoutFragment().length() && target.withoutFragment() == current.withoutFragment();
}

struct TypedField {
    Vector<char> id;
    Vector<char> name;
    Vector<char> value;
    u32 order { 0 };
};

class Content;

struct TextMatch {
    Content* content;
    paint::TextSelection range;
};

class ContentClient {
public:
    virtual u32 contentContextId() const { return 0; }
    virtual u32 contentAllocateContext() { return 0; }
    virtual u32 contentSession() const { return 0; }
    virtual const char* contentPrivateProfile() const { return nullptr; }
    virtual net::LoadGroup* contentLoadGroup() { return nullptr; }
    virtual u64 contentWindowGroup() const { return 0; }
    virtual Content* contentWindow(u32) const { return nullptr; }
    virtual bool contentOpenWindow(Content&, StringView, NavigationRequest*, u32&, bool, bool) { return false; }
    virtual bool contentIsPopup() const { return false; }
    virtual u32 contentNamedWindow(StringView) const { return 0; }
    virtual bool contentWindowClosed(u32) const { return false; }
    virtual u32 contentOpener(u32, bool) { return ~0u; }
    virtual void contentWindowAction(u32, u32) {}
    virtual StringView contentWindowName(const StringView*) { return {}; }
    virtual void contentReady(Content& content) = 0;
    virtual bool contentShowable(Content&) { return false; }
    virtual bool contentBroadcastActive(const Content&) const { return false; }
    virtual device::Access contentDeviceAccess() const { return {}; }
    virtual void contentLoadComplete(Content&) {}
    virtual void contentMiniAppEvent(const Content&, StringView, StringView) {}
    virtual void contentInvalidated(Content& content) = 0;
    virtual void contentNavigate(Content& content, NavigationRequest&& request) = 0;
    virtual void contentCancelNavigation(Content&) = 0;
    virtual usize contentHistoryLength(const Content&) const = 0;
    virtual void contentReload(Content& content) = 0;
    virtual void contentTraverse(Content& content, i32 delta) = 0;
    virtual void contentAddHistory(Content& content, const Ref<HistoryRecord>& record, bool replace) = 0;
    virtual void contentAddFrameHistory(Content&, const Ref<HistoryRecord>&, const Ref<HistoryRecord>&, bool) {}
    virtual void contentFrameRemoved(Content&, u32) {}
    virtual void contentHistoryChanged(Content&) {}
    virtual void contentReplaceDocument(Content& content, StringView markup) = 0;
    virtual void contentStopped(Content&) {}
    virtual bool contentDownload(DownloadRequest&&) { return false; }
    virtual void contentScroll(Content& content, float x, float y) = 0;
    virtual void contentZoom(Content&, const TouchZoom&) {}
    virtual bool contentPan(Content&, const PanGesture&) { return false; }
    virtual void contentPanMoved(Content&, u64, float, float) {}
    virtual bool contentDialog(Content& content, script::DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result) = 0;
    virtual void contentTextInput(Content& content, TextInputState&& state) = 0;
    virtual void contentChoices(ChoiceList&&) {}
    virtual void contentChooseFiles(FileRequest&&) {}
    virtual bool contentSupportsFullscreen() const { return false; }
    virtual void contentMediaChanged(bool) { }
    virtual bool contentFullscreenRequested(bool) { return false; }

protected:
    ~ContentClient() = default;
};

enum class ContentKind : u8 {
    Html,
    Xml,
    Text,
    Image,
};

bool contentKindForType(StringView essence, ContentKind&);

class Content final : public layout::ReplacedContent, private script::ScriptHost, private text::FontSelector, private media::MediaRelay::Owner {
public:
    Content(net::NetworkContext& network, text::FontContext& fonts, css::SharedSheetStore& sheetStore, ContentClient& client, script::ScriptRuntime* runtime, net::Url url, const Screen& screen, u32 documentId, bool compositeFixed = false);
    ~Content();

    Content* contextInTree(u32 id, bool initialBlank);
    u32 namedContextInTree(StringView name);
    u64 windowGroup() const { return m_frameTree->m_client.contentWindowGroup(); }
    u32 contextId() const { return m_frameId; }
    script::ScriptDocument* script() const { return m_script; }
    void inheritWindow(const Ref<DocumentSource>& creator, u16 sandboxFlags);
    Ref<DocumentSource> source() const;
    bool prepareToUnload();
    void unload();
    void releaseWindow();
    void discardScript();

    Content(const Content&) = delete;
    Content& operator=(const Content&) = delete;

    bool begin(ContentKind kind, StringView charset, StringView mime = {}, Content* initialWindow = nullptr);
    bool append(const u8* data, usize length);
    void finish();
    void endInput();
    void finishImage(bool complete);

    void setOriginOverride(const net::Url& origin) { m_originOverride = origin.clone(); }
    void inheritSecurity(bool secure)
    {
        m_inheritsSecurity = true;
        m_inheritedSecurity = secure;
    }
    void setReferrer(StringView value);
    void setLastModified(StringView header);
    void setServerTiming(const net::HeaderList& headers);
    void setPermissionsPolicy(const net::HeaderList& headers);
    void setInsecureRequestPolicy(const net::HeaderList& headers);
    void setInsecureRequestPolicy(StringView policy);
    void setReferrerPolicy(StringView policy) { m_documentReferrerPolicy = net::parseReferrerPolicy(policy, m_documentReferrerPolicy); }
    const net::Url& url() const { return m_url; }
    void replaceUrl(net::Url url)
    {
        if (!m_base.isValid() && !m_frameBase.isValid() && m_url.withoutFragment() != url.withoutFragment())
            m_styleInputsDirty = true;
        m_url = move(url);
        m_history->url = m_url.clone();
    }
    const net::Url& baseUrl() const { return m_base.isValid() ? m_base : m_frameBase.isValid() ? m_frameBase : m_url; }
    StringView title() const { return StringView(m_title.data(), m_title.size()); }
    const ViewportDescription& viewportDescription() const { return m_viewport; }
    bool isParsed() const { return m_parsed; }
    bool isReady() const { return m_parsed && m_pendingSheets == 0; }
    u32 documentId() const { return m_documentId; }
    u32 traceNavigation() const { return m_traceNavigation; }

    void layout(const Screen& screen);
    float shownViewportHeight() const;
    void setPendingScreen(const Screen& screen)
    {
        m_screen = screen;
        m_styleInputsDirty = true;
        m_styleCurrent = false;
    }
    bool update();
    bool needsUpdate() const { return m_needsLayout || m_needsStyleUpdate || m_needsPaint || m_scrollPaintPending; }
    image::Image* imageFor(dom::Element* element) const override;
    float imageDensity(dom::Element* element) const override;
    image::Image* styleImage(StringView source, bool mask) const override;
    layout::GeneratedImage generatedImage(dom::Element* element, const css::Value& value) const override;
    layout::SvgReference svgReference(StringView href) const override;
    paint::SvgImages* svgImages() const override { return &m_svgImages; }
    void paintFrame(dom::Element* element, paint::DisplayList& list, const paint::Rect& rect) const override;
    void purgeSvgCache();
    bool runsScripts() const { return m_runtime != nullptr; }
    bool awaitsRelease() const;
    bool playsMedia();
    void restPausedMedia();
    void collectTypedFields(Vector<TypedField>& fields);
    void setTypedFields(Vector<TypedField>&& fields) { m_typedFields = move(fields); }
    void restoreTypedFields();
    bool hasLayout() const { return m_layout.root() != nullptr; }
    const ViewportGeometry& geometry() const { return m_geometry; }
    void setNavigationTiming(const net::NavigationTiming& timing) { m_navigationTiming = timing; }
    void finishNavigationTiming(const net::ResourceTiming& timing)
    {
        m_navigationTiming.responseEnd = platform::monotonicMicroseconds();
        m_navigationTiming.encodedSize = timing.encodedSize;
        m_navigationTiming.decodedSize = timing.decodedSize;
    }
    float contentWidth() const { return m_layout.contentWidth().toFloat(); }
    float contentHeight() const { return m_layout.contentHeight().toFloat(); }
    u32 canvasColor() const { return m_canvasColor; }
    const Ref<paint::DisplayList>& displayList() const { return m_displayList; }
    float scrollX() const { return m_scrollX; }
    float scrollY() const { return m_scrollY; }
    bool linkAt(float x, float y, net::Url& target, StringView& context);
    void collectIcons(Vector<net::Url>& icons) const;
    bool targetAt(float x, float y, net::Url& link, Vector<char>& linkText, net::Url& image);
    static void foldSearchText(StringView text, Vector<u16, Pool::Layout>& folded);
    void findText(const Vector<u16, Pool::Layout>& text, Vector<TextMatch, Pool::Layout>& matches);
    bool textMatchRect(const paint::TextSelection& range, PlaneRect& rect);
    void showTextMatch(const paint::TextSelection& range);
    void clearTextMatch();
    const paint::TextSelection& textMatch() const { return m_textMatch; }
    bool selectedText(Vector<char>& text);
    bool selectTextAt(float x, float y);
    void clearSelection();
    bool navigateLinkTarget(StringView target, const net::Url& url);
    bool scrollToFragment(StringView fragment, bool parentFrames);
    void followFragment(bool parentFrames);
    bool click(float x, float y);
    void touch(TouchPhase phase, const TouchInput* contacts, usize count);
    void finishPan();
    void startPan(u32 identifier, u64 scroller, bool horizontal);
    const Ref<TouchMap>& touchMap();
    void scrollPannedElement(u64 scroller, float x, float y);
    void resumeAnimations() { scheduleAnimationTick(); }
    void repaintLiveCanvases();
    void setAnchorsDetached(bool detached);
    bool dialogKey(StringView key);
    void setScrollPosition(float x, float y);
    void acceptScrollPosition(float x, float y);
    void setVisualViewport(float scale, float width, float height);
    void setVisible(bool visible, bool notify = true);
    void setFrozen(bool frozen);
    void finishChoices(u32 frame, u32 session, bool accepted, StringView chosen);
    void finishFiles(u32 frame, u32 session, const Vector<ChosenFile>& files);
    void editTextInput(const TextInputEdit& edit, StringView text);
    bool replaceControlText(dom::Element* element, u32 start, u32 end, StringView text, StringView inputType, bool describesText);
    void pressTextInputKey(dom::Element* element, TextInputKey key);
    void insertTextInput(dom::Element* element, const TextInputEdit& edit, StringView text);
    bool acceptsTextInput(dom::Element* element, u32 session) const;
    Content* focusedFrame();
    u32 takeTextInputSession();
    bool placeInRoot(PlaneRect& rect);

private:
    dom::Element* fragmentElement(StringView fragment) const;
    friend class ArticleParser;
    friend class Page;
    class Sheet;
    class ImageLoad;
    class SvgFile;
    class ScriptLoad;
    class LinkPrefetch;
    class Preload;
    class PreloadTarget;
    class Speculation;
    class Frame;
    friend class Sheet;
    friend class ImageLoad;
    friend class SvgFile;
    friend class ScriptLoad;
    friend class Preload;
    friend class PreloadTarget;
    friend class Speculation;

    struct ImageTiming {
        net::Url url;
        net::ResourceTiming timing;
    };

    struct ElementEvent {
        dom::Element* element;
        image::Image* picture;
        bool success;
        bool observedOnly { false };
    };

    enum class ScriptQueue : u8 {
        Parser,
        Deferred,
        Async,
        Dynamic,
    };

    dom::Document& scriptDocument() override { return m_document; }
    StringView scriptContentType() const override { return m_mime.isEmpty() ? StringView("text/html") : StringView(m_mime.data(), m_mime.size()); }
    const net::Url& scriptUrl() const override { return m_url; }
    net::ReferrerPolicy scriptReferrerPolicy() const override { return m_documentReferrerPolicy; }
    const net::Url& scriptOriginUrl() const override { return m_originOverride.isValid() ? m_originOverride : m_url; }
    const net::Url& scriptBaseUrl() const override { return baseUrl(); }
    net::NetworkContext& scriptNetwork() override { return m_network; }
    net::LoadGroup* scriptLoadGroup() override { return m_frameTree->m_client.contentLoadGroup(); }
    u32 scriptTraceNavigation() const override { return m_traceNavigation; }
    void scriptInserted(dom::Node* node) override;
    void takeInsertedElements(Vector<dom::Node*, Pool::Script>& scripts) override;
    void runInsertedElement(dom::Element* element) override;
    void scriptMutated(dom::Node* node, script::Mutation mutation, const script::AttributeChange* change = nullptr) override;
    bool scriptPresentCanvas(dom::Element* element, Ref<image::Image>&& picture) override;
    bool scriptFontsLoading() override;
    int scriptFontCheck(StringView font, StringView text, bool load) override;
    i32 scriptFontFace(script::FontFaceCommand command, u32 id, StringView name, StringView value, const u8* data, usize length) override;
    bool scriptMediaAvailable() const override;
    bool scriptMediaPlays(StringView type, StringView codecs) const override;
    StringView scriptMedia(dom::Element* element, u32 command, StringView source, double value, double extra, double state[10]) override;
    void scriptMediaTracks(dom::Element* element, Vector<media::Track>& tracks) override;
    void scriptChooseMediaTrack(dom::Element* element, u32 index, bool enabled) override;
    u32 scriptCanvasTextState(dom::Element* element, script::TextDirection direction, bool& rightToLeft) override;
    bool scriptCanvasText(dom::Element* element, StringView font, StringView value, bool rightToLeft, bool draw, float strokeWidth, bool serializeFont, script::CanvasText& output) override;
    image::Image* scriptCanvasSource(dom::Element* element) override;
    Ref<image::Image> scriptSvgPixels(const image::Image& picture, u32 width, u32 height) override;
    u32 scriptFrameId(dom::Element* element) override;
    u32 scriptNamedChild(StringView name, u32 parent) override;
    script::ScriptDocument* scriptFrameWindow(u32 id, bool& attached) override;
    bool scriptBroadcastActive() const override;
    void scriptMiniAppEvent(StringView name, StringView json) override
    {
        if (!m_unloaded && m_miniAppBridge)
            m_client.contentMiniAppEvent(*this, name, json);
    }
    bool scriptFrameRelations(u32 id, u32& parent, Vector<u32, Pool::Script>& children) const override;
    bool scriptNavigateFrame(u32 id, const net::Url& url, bool replace) override;
    bool scriptCanNavigateFrame(u32 id) const override;
    bool scriptOpenWindow(StringView target, const net::Url* url, u32& id, bool userActivated = false,
        StringView referrerPolicy = {}, script::ScriptHost* entry = nullptr, bool noopener = false, const script::FormBody* form = nullptr, bool popup = false) override;
    bool scriptIsPopup() const override { return m_frameTree->m_client.contentIsPopup(); }
    bool scriptDomainSettable(StringView value) const override;
    bool scriptWindowClosed(u32 id) const override { return m_frameTree->m_client.contentWindowClosed(id); }
    u32 scriptOpener(u32, bool) override;
    void scriptWindowAction(u32, u32) override;
    u64 scriptWindowGroup() const override { return windowGroup(); }
    u32 scriptContextId() const override { return m_frameId; }
    StringView scriptReferrer() const override { return StringView(m_referrer.data(), m_referrer.size()); }
    double scriptLastModified() const override { return m_lastModified; }
    StringView scriptServerTiming() const override { return StringView(m_serverTiming.data(), m_serverTiming.size()); }
    bool scriptHasUserActivation() const override;
    void scriptNotifyUserActivation() override;
    bool scriptFullscreenAllowed() const override;
    bool scriptEnterFullscreen() override;
    void scriptLeaveFullscreen() override;
    void scriptFullscreenElements(u32 count) override { m_fullscreen.elements = count; }
    bool wantsFullscreen() const { return m_fullscreen.wanted; }
    device::Access scriptDeviceAccess() const override { return m_frameTree->m_client.contentDeviceAccess(); }
    device::FeatureMask scriptDeviceFeatures() const override;
    bool scriptDeviceFocused() const override;
    void focusedFrameChanged();
    StringView scriptWindowName(const StringView* value) override;
    bool scriptOpaqueOrigin() const override { return m_opaqueOrigin; }
    u64 scriptOpaqueOriginId() const override { return m_opaqueOriginId; }
    bool scriptSecureContext() const override;
    bool scriptAllowsAuthorCode() const override { return m_runsScripts && !(m_sandboxFlags & kSandboxScripts); }
    void scriptTouchBlockingChanged() override { m_touchMapDirty = true; }
    bool scriptAllowsForms() const override { return !(m_sandboxFlags & kSandboxForms); }
    bool scriptVisible() const override { return m_visible; }
    bool scriptThrottlesTimers() const override;
    bool scriptWriteMarkup(StringView html) override;
    bool scriptDownload(const net::Url& url, StringView name, StringView policy) override;
    int scriptOpenMarkup(const script::ScriptHost& entry) override;
    usize scriptHistoryLength() const override { return m_client.contentHistoryLength(*this); }
    bool scriptCloseMarkup() override;
    const net::Url& scriptTopOrigin() const override { return m_frameTree->scriptOriginUrl(); }
    bool scriptCrossSiteCookies() const override;
    bool scriptUpgradesInsecure() const override { return m_upgradesInsecure; }
    bool scriptFrozen() const override { return m_frozen; }
    const char* scriptPrivateProfile() const override { return m_frameTree->m_client.contentPrivateProfile(); }
    u32 scriptSession() const override { return m_frameTree->m_client.contentSession(); }
    void scriptAttributeChanged(dom::Element* element, StringView name) override;
    void scriptResizeGeometry(dom::Element* element, double values[9]) override;
    bool scriptElementRect(dom::Element* element, float rect[4]) override;
    void scriptElementRects(dom::Element* element, Vector<float, Pool::Script>& rects) override;
    dom::Node* scriptSelectionLine(dom::Node*, u32&, bool, u32) override;
    bool scriptSvgTransform(dom::Element* element, PlaneTransform& transform) override;
    bool scriptSvgBounds(dom::Element* element, PlaneRect& bounds) override;
    dom::Node* scriptCaretAt(float x, float y, u32& offset) override;
    void scriptPlaceFieldCaret(dom::Element* element, float x, float y) override;
    dom::Node* scriptCaretPosition(float x, float y, u32& offset) override;
    void scriptSelection(dom::Node* first, u32 firstOffset, dom::Node* last, u32 lastOffset) override;
    void scriptTextRects(dom::Node* node, u32 start, u32 end, Vector<float, Pool::Script>& rects) override;
    dom::Element* scriptElementAt(float x, float y) override;
    void scriptElementsAt(float x, float y, Vector<dom::Element*>& elements) override;
    float scriptElementMetric(dom::Element* element, u32 metric) override;
    void scriptElementScrollPosition(dom::Element* element, float& x, float& y) override;
    PlanePoint scriptElementScrollTo(dom::Element* element, float x, float y, script::ScrollBehavior behavior = script::ScrollBehavior::Instant, bool directed = false) override;
    bool scriptScrollPortRect(dom::Element* element, PlaneRect& rect, bool toLocal) override;
    bool scriptReveal(dom::Element* element, const script::RevealOptions& options) override;
    dom::Element* scriptOffsetParent(dom::Element* element) override;
    void scriptViewport(script::ViewportMetrics& metrics) override;
    void scriptVisualViewport(script::VisualViewport& viewport) override;
    bool scriptMatchMedia(StringView query) override;
    void scriptNavigate(const net::Url& url, bool replace) override;
    void scriptReload() override;
    void scriptHistory(i32 delta) override;
    bool scriptPushState(const net::Url* url, bool replace, Vector<u8>&& state) override;
    const Vector<u8>& scriptHistoryState() const override { return m_history->state; }
    u32 scriptHistoryVersion() const override { return m_historyVersion; }
    void scriptAncestorOrigins(Vector<char>& output) const override;
    bool scriptManualScrollRestoration(const bool* value) override;
    void scriptStop() override;
    bool scriptStarted(dom::Element* element) const override { return m_startedScripts.contains(element); }
    StringView scriptUserAgent() override
    {
        const net::LoadGroup* group = scriptLoadGroup();
        return group && !group->userAgent().isEmpty() ? group->userAgent() : m_network.userAgent;
    }
    u64 scriptRenderingTick() override;
    double scriptAnimationClock() const override { return m_resolver.animationFrameTime() ? m_resolver.animationFrameTime() - m_navigationTiming.start / 1000.0 : 0; }
    u32 scriptCreateAnimation() override;
    u32 scriptCommitAnimation(u32, Vector<style::AnimationStyleValue, Pool::Script>&, Arena&) override;
    bool scriptConfigureAnimation(u32, dom::Element*, const style::AnimationTiming&, StringView easing,
        StringView composition, StringView pseudo, const style::AnimationFrameInput*, u32 count, bool updateKeyframes, bool iterationAccumulate) override;
    void scriptAnimationKeyframes(u32, Vector<style::AnimationFrameInput, Pool::Script>&, Arena&) override;
    void scriptWillDetach(dom::Node*) override;
    void scriptWillRemove(dom::Node*) override;
    void scriptAnimations(dom::Node*, bool subtree, Vector<u32, Pool::Script>&) override;
    bool scriptAnimationInfo(u32, style::AnimationInfo&) const override;
    bool scriptAnimationAction(u32, style::AnimationAction, double, dom::Element*) override;
    bool scriptRenderedText(dom::Element* element, Vector<u16, Pool::Layout>& output) override;
    u8 scriptRegisterProperty(StringView name, StringView syntax, bool inherits, const StringView* initial) override;
    bool scriptComputedStyle(dom::Element* element, StringView property, StringView pseudo, Vector<char>& output) override;
    void scriptScrollTo(float x, float y, script::ScrollBehavior behavior = script::ScrollBehavior::Instant, bool directed = false) override;
    void scriptScrollPosition(float& x, float& y) override;
    bool scriptImage(dom::Element* element, script::ImageMetrics& metrics) override;
    bool scriptPendingActivity(dom::Element* element) override;
    bool scriptDialog(script::DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result) override;
    void scriptFocus(dom::Element* element, bool focused, bool visible) override;
    void scriptOpenChoices(dom::Element* element, ChoiceList&& list) override;
    void scriptChooseFiles(dom::Element* element, FileRequest&& request) override;
    void scriptSelectionChanged(dom::Element* element) override;
    u32 scriptSheetState(dom::Node*, bool*, bool) override;
    int scriptStyleSheet(dom::Node* node, bool write, StringView text, Vector<char>& output) override;
    const net::NavigationTiming& scriptNavigationTiming() const override { return m_navigationTiming; }
    void scriptModuleChanged() override { scheduleScriptTask(); }
    void scriptAdoptedSheetsChanged() override;
    void scriptAdoptStyleSheets(const u32* ids, const StringView* sources, dom::Node* const* scopes, usize count) override;
    void publishTextInput();
    void scheduleTextInput();
    static void textInputDue(void* opaque);

    Frame* frameFor(dom::Element* element) const;
    Frame* findFrame(u32 id) const;
    void frameContents(Vector<Content*, Pool::Dom>& contents) const;
    bool sharesOrigin(const Content&) const;
    bool accepts(const HistoryRecord&) const;
    Ref<HistoryRecord> nextHistory(const net::Url& url) const;
    bool canNavigate(const Content* target, const Content* parent, bool userActivated) const;
    bool navigateExisting(u32 id, NavigationRequest&& request);
    void queueJavascriptUrl(const net::Url& url);
    void setHistory(Ref<HistoryRecord> record)
    {
        m_history = move(record);
        ++m_historyVersion;
    }
    void navigateToFragment(const net::Url& url, bool replace);
    static void hashChangeFired(void* self);
    void saveHistoryScroll();
    void showHistory(const Ref<HistoryRecord>& record);
    void traverseFrames(const Vector<Ref<HistoryRecord>>& records);
    void saveFrameScroll(const Vector<Ref<HistoryRecord>>& records);
    bool runJavascriptUrl(const net::Url& url, Vector<char>& markup);
    static void javascriptUrlFired(void* self);
    NavigationRequest navigationRequest(const net::Url& url, StringView policy, bool userActivated, const script::FormBody* form = nullptr) const;
    bool parseAddress(StringView source, net::Url& url) const;
    Frame* findNamedFrame(StringView name);
    Content* touchTarget(TouchInput& input, dom::Node*& target);
    void followLinkAt(float x, float y);
    bool dispatchTouch(TouchPhase phase, const TouchInput* contacts, dom::Node* const* targets, usize count, bool singleContact);
    struct TouchRestriction {
        PlaneTransform local;
        u8 directions;
    };
    u8 touchActions(dom::Node* target, bool stopAtScrollContainer, Vector<TouchRestriction>* restrictions = nullptr);
    class TouchMapBuilder;
    bool frameToParent(PlaneTransform& transform) const;
    void updatePinch(TouchPhase phase);
    struct GestureScrollTarget {
        u32 frameId { 0 };
        u32 epoch { 0 };
        dom::Element* element { nullptr };
        bool latched { false };
        bool moved { false };
    };
    bool panTouch(dom::Node* start, float dx, float dy, GestureScrollTarget& target);
    Content* touchScrollOwner(const GestureScrollTarget& target);
    void endTouchScroll(const GestureScrollTarget& target);
    bool delegatePan(const TouchInput& point, float slop);
    static void touchMomentum(void* context);
    void stopTouchMomentum();
    static void scrollAnimationTick(void* context);
    void applyElementScroll(dom::Element* element, float x, float y);
    void applyViewportScroll(float x, float y);
    bool scheduleSmoothScroll(dom::Element* element, float fromX, float fromY, float x, float y, script::ScrollBehavior behavior);
    u16 frameSandboxFlags(dom::Element* element) const;
    template <class Visit> void visitContents(Visit visit);
    void consumeUserActivation();
    void fullscreenAction(dom::Element* element, const char* action);
    void settleFullscreen();
    Content* fullscreenHolder() const;
    static u16 parseSandboxFlags(StringView tokens);
    static u16 responseSandboxFlags(const net::HeaderList&);
    void addFrame(dom::Element* element);
    void pruneFrames();
    void reapFrames();
    static void reapFramesFired(void* self);
    void destroyFrame(Frame* frame);
    bool canEmbed(const net::Url& url, const net::HeaderList& headers) const;
    bool framesLoading() const;
    void invalidatePaint(dom::Element* element);
    void invalidateSvgPaint(dom::Node* node);
    void beginPaintRebuild();
    void finishPaintRebuild();
    void frameChanged(dom::Element* element);
    bool rectInPage(dom::Element* element, PlaneRect& rect);
    void focusFrame();

    void discover();
    void discoverThrough(dom::Element* script, const dom::Element* unfinished = nullptr);
    bool advanceParser(usize leave = 0, bool writing = false);
    bool hasSubstantialContent();
    void showParsedContent();
    bool parserBlockedByStyles();
    void discoverElement(dom::Element* element, bool dynamic);
    void discoverInserted(dom::Node* root);
    void addInlineSheet(dom::Element* element);
    void addLinkedSheet(dom::Element* element);
    void preloadModule(dom::Element* element);
    void followLinkHints(dom::Element* element);
    void startPrefetch();
    void cancelPrefetches();
    static void prefetchFinished(void* context);
    static void scanMarkup(void* context, StringView markup);
    void releaseHeldRequests();
    void endSpeculation();
    void completeOptions(net::LoadOptions& options, bool upgradesInsecure);
    bool startLoad(PreloadTarget& target, const net::Url& url, const net::LoadOptions& options, StringView integrity);
    Preload* findPreload(const net::Url& url, const net::LoadOptions& options) const;
    Preload* preload(const net::Url& url, const net::LoadOptions& options, StringView integrity, bool link);
    void preloadLink(dom::Element* element);
    template<typename Predicate>
    bool linksPreload(Predicate predicate) const;
    static bool requestsUpgrade(StringView policy);
    const net::Url& fallbackBaseUrl() const { return m_frameBase.isValid() ? m_frameBase : m_url; }
    template<typename Tag>
    bool isLazyImage(const Tag& element) const;
    bool observesImage(dom::Element* element) const;
    void settlePreload(Preload* preload);
    void releasePreload(Preload* preload);
    void releasePausedPreloads();
    void releaseUnusedPreloads();
    void refreshXmlSheets();
    Sheet* sheetFor(dom::Node* node) const;
    Sheet* sheetFor(dom::Element* element) const { return sheetFor(dom::asNode(element)); }
    Sheet* createSheet(Sheet* parent, const css::MediaQueryList* media, Atom layer, dom::Node* owner);
    void destroySheet(Sheet* sheet);
    bool isAttached(const Sheet& sheet) const;
    static bool isSettled(const Sheet& sheet);
    void releaseSheet(Sheet* sheet);
    void releaseRemovedSheets();
    void detachSheet(Sheet&);
    void parseSheet(Sheet& sheet, StringView text);
    void startImports(Sheet& sheet);
    void sheetFinished(Sheet& sheet);
    const css::MediaQueryList* parseMedia(StringView text);
    class MediaDownload;
    struct MediaPlayer {
        dom::Element* element;
        void* backend;
        net::Url url;
        Ref<image::Image> frame;
        media::MediaRelay* relay { nullptr };
        MediaDownload* download { nullptr };
        bool fromFile { false };
        bool completeNotified { false };
        bool playRequested { false };
        bool counted { false };
        bool resting { false };
        bool muted { false };
        double volume { 1 };
        double playbackRate { 1 };
        double seekTo { -1 };
        bool readsPixels { false };
        u32 layerWidth { 0 };
        u32 layerHeight { 0 };
    };
    bool showMediaLayer(MediaPlayer& player, u32 width, u32 height);
    void replaceMediaFrame(MediaPlayer& player, Ref<image::Image>&& frame);
    void takeMediaFrame(MediaPlayer& player, bool readsPixels);
    void destroyMediaPlayer(MediaPlayer& player);
    bool relayMedia(MediaPlayer& player, bool video);
    void replaceMediaBackend(MediaPlayer& player, void* backend);
    void prepareMediaRequest(net::LoadOptions& options) override;
    bool acceptsMediaFrom(const net::Url& url) override;
    void countPlaying(MediaPlayer& player, bool playing);
    bool framePoint(const layout::Box& box, float x, float y, float& frameX, float& frameY) const;
    Vector<MediaPlayer, Pool::Image> m_mediaPlayers;
    class FontLoad;
    enum class ScriptFontStatus : u8 {
        Unloaded,
        Loading,
        Loaded,
        Error,
    };
    struct ScriptFont {
        u32 id { 0 };
        css::FontFaceRule rule {};
        Vector<char, Pool::Font> family;
        Vector<css::FontSource, Pool::Style> sources;
        Vector<css::UnicodeRange, Pool::Style> ranges;
        Arena arena { Pool::Font, 1024 };
        Ref<text::FontFace> face;
        FontLoad* load { nullptr };
        usize decodedBytes { 0 };
        u32 nextSource { 0 };
        ScriptFontStatus status { ScriptFontStatus::Unloaded };
        bool member { false };
    };
    struct WebFont {
        const css::FontFaceRule* rule;
        const net::Url* base { nullptr };
        Ref<text::FontFace> face;
        ScriptFont* script { nullptr };
        bool requested { false };
        bool pending { false };
    };
    FontLoad* fontLoad(net::Url url);
    ScriptFont* scriptFont(u32 id);
    bool advanceScriptFont(ScriptFont& font);
    void scriptFontChanged(ScriptFont& font);
    void collectScriptFonts();
    void collectWebFonts(const css::StyleSheet& sheet, const net::Url& url, const css::MediaEnvironment& environment, const Vector<WebFont, Pool::Font>& previous);
    void resolveWebFont(WebFont& font);
    void requestWebFont(WebFont& font);
    bool hasFamily(StringView family) const override;
    Ref<text::FontFace> selectFace(StringView family, const text::FontRequest& request, u32 code) override;
    u32 generation() const override { return m_fontGeneration; }

    Vector<FontLoad*, Pool::Font> m_fontLoads;
    Vector<WebFont, Pool::Font> m_webFonts;
    Vector<ScriptFont*, Pool::Font> m_scriptFonts;
    Vector<u32, Pool::Font> m_scriptFontChanges;
    u32 m_scriptFontId { 0 };
    u32 m_fontGeneration { 1 };
    usize m_fontTransferBytes { 0 };
    usize m_fontDecodedBytes { 0 };
    void orderSheets();
    void collectEntries(const Vector<Sheet*, Pool::Style>& sheets, Vector<style::SheetEntry, Pool::Style>& entries, const css::MediaEnvironment& environment, const Vector<WebFont, Pool::Font>& previousFonts, dom::Node* treeScope = nullptr);
    void refreshBase();
    void collectText(dom::Node* node, Vector<char, Pool::Dom>& output) const;
    void addImage(dom::Element* element, bool resume = false);
    bool shouldLazyLoad(dom::Element* element) const;
    void refreshImages();
    void resumeLazyImages();
    bool imagesBlockLoad() const;
    ImageLoad* findImage(const net::Url& url, const net::LoadOptions& options) const;
    ImageSource chooseImageSource(dom::Element* element, bool resume = false) const;
    ImageProgress imageProgress(const net::Url& url, net::LoadOptions& options) const;
    float renderedImageWidth(dom::Element* image) const;
    bool hasAutomaticSizes(dom::Element* image) const;
    void updateAutomaticImages();
    float automaticImageWidth(dom::Element* image) const;
    css::MediaEnvironment mediaEnvironment(const ViewportDescription& viewport) const;
    float imageDensityTarget() const { return m_screen.pixelRatio > 0 ? m_screen.pixelRatio : 1; }
    bool setImageDensity(dom::Element* element, float density);
    image::Image* loadImage(const net::Url& url, dom::Element* element, bool mask = false);
    image::Image* loadImage(const net::Url& url, net::LoadOptions& options, bool upgradesInsecure);
    void loadStyleImages();
    void rebuildImageOwners();
    u32 styleImageIndex(StringView source, bool mask) const;
    void loadSvgFiles();
    void svgFileFinished();
    void imageChanged();
    void imageLayoutChanged(dom::Element* element);
    void imageLayoutChanged(const image::Image* changed);
    void imageFinished(ImageLoad& load);
    void relayout();
    bool abandonLayout();
    void restyle();
    void finishRestyles();
    void layoutUpdated();
    void refreshFieldText(dom::Element* element);
    void describeField(dom::Element* element, const layout::Box& box, TextInputState& state);
    void revealFieldCaret(dom::Element* element, u32 caret);
    void clampScrollPosition(const layout::Box* box, float& x, float& y);
    struct SnapTarget {
        dom::Element* container;
        dom::Element* x;
        dom::Element* y;
        float positionX;
        float positionY;
    };
    bool snapScroll(dom::Element* container, float& x, float& y, bool directed = false, const SnapTarget* follow = nullptr);
    static bool scrollsContent(const layout::Box& box);
    const layout::Box* snapScrollerFor(const layout::Box& box) const;
    void forgetSnapTarget(const dom::Element* container);
    void restoreSnapPositions();
    bool settleScroll(dom::Element* element, float dx, float dy);
    void finishAnimationUpdate();
    void scheduleAnimationTick();
    u64 updateAnimationFrameTime();
    void sampleIndependentAnimations(dom::Element* element);
    bool animatesOutOfSight(const dom::Element* element) const;
    void adoptFrameViewport();
    void layoutLoadedFrames();
    void ensureLayout();
    const layout::Box* offsetParentBox(const layout::Box& box) const;
    void findTextIn(const layout::Box& box, const Vector<u16, Pool::Layout>& text, Vector<TextMatch, Pool::Layout>& matches);
    void revealRect(const layout::Box& start, PlaneRect rect, const PlaneRect& margin, const script::RevealOptions& options);
    void openFragmentAncestors(dom::Element* target);
    float offsetMetric(dom::Element* element, const layout::Box& box, u32 metric) const;
    bool usedShorthand(dom::Element* element, css::PropertyId shorthand, StringView pseudo, Vector<char>& output);
    void ensureStyle();
    void noteParsedContent();
    bool noteParsedChildren(dom::Element* parent);
    void rememberOpenElements();
    void refreshDeferredFormState();
    void updateStyleInputs(const css::MediaEnvironment& environment);
    void layoutChanged() { m_document.invalidateLayoutTree(); m_resolver.invalidateAll("layout"); styleChanged(); }
    bool invalidateLocalMutation(dom::Node* node);
    void scriptSheetsChanged();
    void invalidateMutationStyle(dom::Node* node, script::Mutation mutation, const script::AttributeChange* change);
    void styleChanged()
    {
        m_styleInputsDirty = true;
        treeChanged();
    }
    void treeChanged()
    {
        m_needsLayout = true;
        m_styleCurrent = false;
    }
    bool sheetPlacementChanged() const;
    bool bearsSheet(dom::Node* node) const;
    void elementStyleChanged() { m_needsStyleUpdate = true; m_styleCurrent = false; }
    void paint();
    bool awaitsScriptChanges() const;
    bool defersRendering();
    void restAfterRendering(u64 started);
    u32 renderingRest() const;
    void invalidate(u32 delay);
    static void invalidationFired(void* self);
    static void renderingFired(void* self);
    bool letsDueTimersRunFirst() const;
    void renderChanges();
    static void cssAnimationTick(void* self);
    float layoutViewportWidth() const;
    bool isFrameWithoutScrolling() const;
    void viewportHolds(bool& horizontal, bool& vertical);
    css::MediaEnvironment mediaEnvironment() const;
    bool isConnected(dom::Node* node) const;
    void watchNodeRelease(bool watching);
    bool usesNodes(const dom::DetachedTree& tree) const;
    void forgetNodes(const dom::DetachedTree& tree);
    bool isClassicScript(dom::Element* element) const;
    void prepareScript(dom::Element* element, bool parserInserted);
    void executeScript(dom::Element* element, const script::PreparedScript* prepared, StringView source, StringView url);
    bool prepareClassic(ScriptLoad& load);
    static void classicPrepared(void* context);
    void scriptLoadFinished(ScriptLoad& load);
    void prepareModule(ScriptLoad& load);
    void destroyScriptLoad(ScriptLoad* load);
    void runScripts();
    void checkLoadEvent();
    static void scriptTaskFired(void* self);
    void updateVisibility(bool visible, Vector<Content*, Pool::Dom>* changed);
    void scheduleScriptTask();
    void queueScrollEvent(dom::Element* element);
    void queueScrollEnd(dom::Element* element);
    void panElement(dom::Element* element, float x, float y);

    net::NetworkContext& m_network;
    text::FontContext& m_fonts;
    text::GlyphCache* m_canvasGlyphs { nullptr };
    ContentClient& m_client;
    script::ScriptRuntime* m_runtime;
    script::ScriptDocument* m_script { nullptr };
    Content* m_initialWindowContent { nullptr };
    bool m_initialWindow { false };
    dom::Element* m_focusedControl { nullptr };
    Vector<char> m_focusValue;
    u32 m_textInputSession { 0 };
    u32 m_choiceSession { 0 };
    u32 m_fileSession { 0 };
    u32 m_textInputRevision { 0 };
    bool m_userEdited { false };
    net::Url m_url;
    net::Url m_base;
    dom::Element* m_baseElement { nullptr };
    bool m_baseStale { false };
    net::Url m_frameBase;
    net::Url m_originOverride;
    Content* m_embedder { nullptr };
    Content* m_focusedFrame { nullptr };
    u32 m_lastTextInputSession { 0 };
    Vector<TypedField> m_typedFields;
    bool m_keyboardRequested { false };
    bool m_keyboardShown { false };
    Content* m_frameTree { this };
    Vector<Frame*, Pool::Dom> m_frames;
    Vector<Frame*, Pool::Dom> m_retiredFrames;
    net::TimerId m_frameReapTimer;
    usize m_frameBytes { 0 };
    u32 m_frameCount { 0 };
    u32 m_frameDepth { 0 };
    enum SandboxFlag : u16 {
        kSandboxOrigin = 1, kSandboxScripts = 2, kSandboxForms = 4, kSandboxModals = 8,
        kSandboxOtherNavigation = 16, kSandboxTopNavigation = 32, kSandboxTopNavigationWithActivation = 64,
        kSandboxPopups = 128, kSandboxPropagate = 256, kSandboxDomain = 512, kSandboxDownloads = 1024,
    };
    u16 m_sandboxFlags { 0 };
    net::OpenerPolicy m_openerPolicy { net::OpenerPolicy::UnsafeNone };
    bool m_opaqueOrigin { false };
    u64 m_opaqueOriginId { 0 };
    bool m_inheritsSecurity { false };
    bool m_inheritedSecurity { false };
    bool m_upgradesInsecure { false };
    device::PermissionsPolicy m_permissionsPolicy;
    bool m_frozen { false };
    bool m_unloaded { false };
    bool m_miniAppBridge { false };
    u32 m_frameId { 0 };
    bool m_frameResized { false };
    bool m_visualViewportResized { false };
    bool m_screenTurned { false };
    script::VisualViewport m_visualViewport;
    bool m_colorSchemeChanged { false };
    bool m_frameGeometryChanged { false };
    css::SharedSheetStore& m_sharedSheetStore;
    const Ref<css::SheetStore> m_sheetStore;
    AtomTable& m_atoms;
    dom::Document m_document;
    style::StyleResolver m_resolver;
    layout::LayoutEngine m_layout;
    Ref<paint::DisplayList> m_displayList;
    paint::PaintCache m_paintCache;
    mutable paint::SvgImages m_svgImages;
    paint::PaintCache::Rebuild m_paintRebuild;
    Vector<const dom::ElementData*, Pool::Style> m_unpaintedElements;
    bool m_paintRebuildPending { false };
    Arena m_arena;
    Vector<Sheet*, Pool::Style> m_sheets;
    Vector<Sheet*, Pool::Style> m_allSheets;
    HashMap<dom::Node*, Sheet*, DefaultHash<dom::Node*>, Pool::Style> m_nodeSheets;
    struct OpenElement {
        dom::Element* element;
        bool empty;
    };
    Vector<OpenElement, Pool::Dom> m_openElements;
    u32 m_nextSheetId { 0 };
    Vector<const css::StyleSheet*, Pool::Style> m_retiredSheets;
    struct ConstructedSheet {
        u32 id;
        const css::StyleSheet* sheet;
        Vector<char, Pool::Style> source;
    };
    Vector<ConstructedSheet, Pool::Style> m_constructedSheets;
    struct AdoptedSheet {
        u32 id;
        dom::Node* scope;
        bool connected;
    };
    Vector<AdoptedSheet, Pool::Style> m_adoptedSheets;
    net::NavigationTiming m_navigationTiming;
    Vector<ImageLoad*, Pool::Image> m_imageLoads;
    struct StyleImage {
        Vector<char, Pool::Image> source;
        Ref<image::Image> image;
        u32 next;
        bool mask;
        bool generated { false };
    };
    mutable Vector<StyleImage, Pool::Image> m_styleImages;
    mutable HashMap<u32, u32, DefaultHash<u32>, Pool::Image> m_styleImageIndex;
    usize m_requestedStyleImages { 0 };
    mutable Vector<net::Url, Pool::Image> m_requestedSvgFiles;
    Vector<SvgFile*, Pool::Image> m_svgFiles;
    Vector<ScriptLoad*, Pool::Script> m_scriptLoads;
    Vector<LinkPrefetch*, Pool::Network> m_prefetches;
    net::TimerId m_prefetchTimer;
    Vector<Preload*, Pool::Network> m_preloads;
    Speculation* m_speculation { nullptr };
    usize m_preloadBytes { 0 };
    HashMap<void*, u8, DefaultHash<void*>, Pool::Script> m_startedScripts;
    Vector<dom::Node*, Pool::Script> m_insertedElements;
    Vector<ElementEvent, Pool::Script> m_elementEvents;
    Vector<ImageTiming, Pool::Image> m_imageTimings;
    Vector<dom::Element*, Pool::Dom> m_scrolledElements;
    Vector<SnapTarget, Pool::Dom> m_snapTargets;
    Vector<dom::Element*, Pool::Script> m_pendingScrollEvents;
    Vector<dom::Element*, Pool::Script> m_pendingScrollEnds;
    struct ScrollAnimation {
        dom::Element* element;
        float startX, startY, endX, endY;
        u64 start;
        float duration;
    };
    Vector<ScrollAnimation> m_scrollAnimations;
    net::TimerId m_scrollAnimationTimer;
    float m_fragmentScrollX { 0 };
    float m_fragmentScrollY { 0 };
    bool m_followsFragment { false };
    net::TimerId m_cssAnimationTimer;
    u64 m_cssAnimationDeadline { 0 };
    double m_animationFrameTime { 0 };
    bool m_samplingAnimationFrame { false };
    struct TouchRoute {
        TouchInput last;
        TouchInput local;
        u32 frameId;
        u32 epoch;
        bool pinchAllowed;
    };
    u32 m_touchEpoch { 0 };
    u32 m_nextTouchEpoch { 0 };
    Vector<TouchRoute> m_touchRoutes;
    bool m_touchHadMultiple { false };
    struct Pinch {
        float span { 0 }, centerX { 0 }, centerY { 0 };
        bool active { false };
        bool rejected { false };
    };
    Pinch m_pinch;
    struct TouchPan {
        dom::Node* target { nullptr };
        u32 identifier { 0 };
        float startX, startY, lastX, lastY;
        float screenStartX, screenStartY;
        u8 directions { 0 };
        TouchVelocity velocity;
        bool scrolling { false };
        bool blocked { false };
        bool delegated { false };
        bool answered { false };
        Vector<TouchRestriction> restrictions;
        GestureScrollTarget scroller;
    };
    TouchPan m_touchPan {};
    GestureScrollTarget m_delegatedScroller;
    bool m_applyingPannedScroll { false };
    bool m_anchorsDetached { false };
    Ref<TouchMap> m_touchMap;
    bool m_touchMapDirty { true };
    struct Momentum {
        dom::Node* target { nullptr };
        float x { 0 }, y { 0 };
        u64 timestamp { 0 };
        net::TimerId timer;
        GestureScrollTarget scroller;
    };
    Momentum m_touchMomentum;
    HashMap<u32, u32, DefaultHash<u32>, Pool::Image> m_imagesByUrl;
    HashMap<void*, image::Image*, DefaultHash<void*>, Pool::Image> m_elementImages;
    HashMap<dom::Element*, bool, DefaultHash<dom::Element*>, Pool::Image> m_imageElements;
    HashMap<dom::Element*, float, DefaultHash<dom::Element*>, Pool::Image> m_imageDensities;
    HashMap<dom::Element*, float, DefaultHash<dom::Element*>, Pool::Image> m_imageWidths;
    HashMap<void*, Ref<image::Image>, DefaultHash<void*>, Pool::Image> m_canvasImages;
    usize m_canvasPixels { 0 };
    Vector<dom::Element*, Pool::Image> m_unpaintedCanvases;
    Screen m_screen;
    const bool m_runsScripts { m_screen.preferences.runsScripts };
    net::TimerId m_invalidationTimer;
    net::TimerId m_renderingTimer;
    u64 m_invalidationDeadline { 0 };
    u32 m_invalidationDelay { 0 };
    bool m_textInputStale { false };
    net::TimerId m_scriptTimer;
    net::TimerId m_javascriptTimer;
    Vector<net::Url> m_javascriptUrls;
    Ref<HistoryRecord> m_history;
    struct HashChange {
        net::Url from;
        net::Url to;
    };
    void dispatchHashChange(const HashChange& change);
    Vector<HashChange> m_hashChanges;
    net::TimerId m_hashChangeTimer;
    u32 m_historyVersion { 0 };
    bool m_loadFinished { false };
    bool m_frameLoadInProgress { false };
    bool m_frameLoadMuted { false };
    bool m_stopped { false };
    paint::TextSelection m_pageSelection {};
    paint::TextSelection m_textMatch {};
    bool m_visible { true };
    Vector<char, Pool::Dom> m_charset;
    Vector<char, Pool::Dom> m_title;
    Vector<char, Pool::Dom> m_referrer;
    double m_lastModified { __builtin_nan("") };
    Vector<char, Pool::Dom> m_serverTiming;
    net::ReferrerPolicy m_documentReferrerPolicy { net::ReferrerPolicy::StrictOriginWhenCrossOrigin };
    u64 m_userActivationUntil { 0 };
    struct {
        Vector<u32> leaving;
        u32 elements { 0 };
        bool wanted { false };
        bool entered { false };
        bool left { false };
    } m_fullscreen;
    ViewportDescription m_viewport;
    bool m_desktopLayout { false };
    ViewportGeometry m_geometry {};
    u32 m_canvasColor { 0xffffffffu };
    u32 m_canvasBackground { 0 };
    u32 m_pendingSheets { 0 };
    Vector<char, Pool::Style> m_preferredStyleSet;
    u32 m_pendingImages { 0 };
    u32 m_documentId;
    u32 m_traceNavigation;
    const bool m_compositeFixed;
    float m_scrollX { 0 };
    float m_scrollY { 0 };
    float m_heldX { 0 };
    float m_heldY { 0 };
    Vector<char> m_mime;
    ContentKind m_kind { ContentKind::Html };
    Ref<image::Image> m_documentImage;
    bool m_parsed { false };
    bool m_streamingScripts { false };
    bool m_scriptCreatedParser { false };
    bool m_replacedNetworkMarkup { false };
    u32 m_parserScriptDepth { 0 };
    usize m_parserInsertionLeave { 0 };
    bool m_parserInsertionDefined { false };
    bool m_ignoreDestructiveWrites { false };
    dom::Element* m_parserBlocked { nullptr };
    HashMap<dom::Element*, bool, DefaultHash<dom::Element*>, Pool::Dom> m_discoveredParserElements;
    bool m_titleSeen { false };
    bool m_needsLayout { false };
    bool m_needsStyleUpdate { false };
    bool m_styleCurrent { false };
    bool m_styleInputsDirty { true };
    bool m_sheetPlacementStale { false };
    bool m_adoptedSheetsStale { false };
    bool m_scrollPaintPending { false };
    bool m_refreshImages { true };
    bool m_needsPaint { false };
    bool m_scriptChangesUnrendered { false };
    bool m_contentShown { false };
    bool m_scrollNeedsPaint { false };
    u64 m_renderingDeferredSince { 0 };
    u64 m_renderingRestUntil { 0 };
    bool m_contentLoaded { false };
    bool m_windowLoaded { false };
    bool m_runningScripts { false };
    bool m_shownWhileParsing { false };
    net::TimerId m_textInputTimer;
    Vector<const dom::ElementData*, Pool::Style> m_redecoratedElements;
    mutable HashMap<dom::Element*, bool, DefaultHash<dom::Element*>, Pool::Image> m_awaitedImageOwners;
    bool m_generatedImageArrived { false };
};

}
