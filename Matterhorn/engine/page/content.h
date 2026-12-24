#pragma once

#include "paint/painter.h"

#include "layout/layout_engine.h"
#include "net/resource_loader.h"
#include "net/opener_policy.h"
#include "page/viewport.h"
#include "page/text_input.h"
#include "page/touch_input.h"
#include "page/touch_map.h"
#include "paint/display_list.h"
#include "script/script_document.h"

namespace mh::text { class GlyphCache; }

namespace mh::page {

class Content;
class Page;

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
};

class ContentClient {
public:
    virtual u32 contentContextId() const { return 0; }
    virtual u32 contentAllocateContext() { return 0; }
    virtual u32 contentWindowGroup() const { return 0; }
    virtual Content* contentWindow(u32) const { return nullptr; }
    virtual bool contentOpenWindow(Content&, StringView, const net::Url*, u32&, bool, bool, StringView) { return false; }
    virtual u32 contentNamedWindow(StringView) const { return 0; }
    virtual bool contentWindowClosed(u32) const { return false; }
    virtual u32 contentOpener(u32, bool) { return ~0u; }
    virtual void contentWindowAction(u32, u32) {}
    virtual StringView contentWindowName(const StringView*) { return {}; }
    virtual void contentReady(Content& content) = 0;
    virtual bool contentBroadcastActive(const Content&) const { return false; }
    virtual void contentLoadComplete(Content&) {}
    virtual void contentMiniAppEvent(const Content&, StringView, StringView) {}
    virtual void contentInvalidated(Content& content) = 0;
    virtual void contentNavigate(Content& content, NavigationRequest&& request) = 0;
    virtual void contentCancelNavigation(Content&) = 0;
    virtual usize contentHistoryLength(const Content&) const = 0;
    virtual void contentReload(Content& content) = 0;
    virtual void contentTraverse(Content& content, i32 delta) = 0;
    virtual void contentPushState(Content& content, const net::Url& url, bool replace) = 0;
    virtual void contentScroll(Content& content, float x, float y) = 0;
    virtual void contentZoom(Content&, const TouchZoom&) {}
    virtual bool contentPan(Content&, const PanGesture&) { return false; }
    virtual void contentPanMoved(Content&, u64, float, float) {}
    virtual bool contentDialog(Content& content, script::DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result) = 0;
    virtual void contentTextInput(Content& content, TextInputState&& state) = 0;

protected:
    ~ContentClient() = default;
};

enum class ContentKind : u8 {
    Html,
    Xml,
    Text,
    Image,
};

class Content final : public layout::ReplacedContent, private script::ScriptHost, private text::FontSelector {
public:
    Content(net::NetworkContext& network, text::FontContext& fonts, ContentClient& client, script::ScriptRuntime* runtime, net::Url url, const Screen& screen, u32 documentId, bool compositeFixed = false);
    ~Content();

    Content* contextInTree(u32 id, bool initialBlank);
    u32 namedContextInTree(StringView name);
    u32 windowGroup() const { return m_frameTree->m_client.contentWindowGroup(); }
    u32 contextId() const { return m_frameId; }
    script::ScriptDocument* script() const { return m_script; }
    void inheritWindow(Content& creator, u16 sandboxFlags);
    bool prepareToUnload();
    void unload();

    Content(const Content&) = delete;
    Content& operator=(const Content&) = delete;

    bool begin(ContentKind kind, StringView charset, StringView mime = {}, Content* initialWindow = nullptr);
    bool append(const u8* data, usize length);
    void finish();
    void finishImage(bool complete);

    void setOriginOverride(const net::Url& origin) { m_originOverride = origin.clone(); }
    void setReferrer(StringView value);
    void setLastModified(StringView header);
    void setServerTiming(const net::HeaderList& headers);
    void setReferrerPolicy(StringView policy) { m_documentReferrerPolicy = net::parseReferrerPolicy(policy, m_documentReferrerPolicy); }
    const net::Url& url() const { return m_url; }
    void replaceUrl(net::Url url)
    {
        if (!m_base.isValid() && !m_frameBase.isValid() && m_url.withoutFragment() != url.withoutFragment())
            m_styleInputsDirty = true;
        m_url = move(url);
    }
    const net::Url& baseUrl() const { return m_base.isValid() ? m_base : m_frameBase.isValid() ? m_frameBase : m_url; }
    StringView title() const { return StringView(m_title.data(), m_title.size()); }
    const ViewportDescription& viewportDescription() const { return m_viewport; }
    bool isParsed() const { return m_parsed; }
    bool isReady() const { return m_parsed && m_pendingSheets == 0; }
    u32 documentId() const { return m_documentId; }
    u32 traceNavigation() const { return m_traceNavigation; }

    void layout(const Screen& screen);
    void setPendingScreen(const Screen& screen)
    {
        m_screen = screen;
        m_styleInputsDirty = true;
        m_styleCurrent = false;
    }
    bool update();
    bool needsUpdate() const { return m_needsLayout || m_needsStyleUpdate || m_needsPaint || m_scrollPaintPending; }
    image::Image* imageFor(dom::Element* element) const override;
    image::Image* styleImage(StringView source, bool mask) const override;
    void paintFrame(dom::Element* element, paint::DisplayList& list, const paint::Rect& rect) const override;
    void purgeSvgCache();
    bool hasLayout() const { return m_layout.root() != nullptr; }
    const ViewportGeometry& geometry() const { return m_geometry; }
    void setNavigationTiming(const net::NavigationTiming& timing) { m_navigationTiming = timing; }
    void finishNavigationTiming() { m_navigationTiming.responseEnd = platform::monotonicMicroseconds(); }
    float contentWidth() const { return m_layout.contentWidth().toFloat(); }
    float contentHeight() const { return m_layout.contentHeight().toFloat(); }
    u32 canvasColor() const { return m_canvasColor; }
    const Ref<paint::DisplayList>& displayList() const { return m_displayList; }
    float scrollX() const { return m_scrollX; }
    float scrollY() const { return m_scrollY; }
    bool linkAt(float x, float y, net::Url& target, StringView& context);
    bool navigateLinkTarget(StringView target, const net::Url& url);
    bool fragmentPosition(StringView fragment, float& x, float& y) const;
    bool click(float x, float y);
    void touch(TouchPhase phase, const TouchInput* contacts, usize count);
    void finishPan();
    void startPan(u32 identifier, u64 scroller, bool horizontal);
    const Ref<TouchMap>& touchMap();
    void scrollPannedElement(u64 scroller, float x, float y);
    void resumeAnimations() { scheduleAnimationTick(); }
    void setAnchorsDetached(bool detached);
    bool dialogKey(StringView key);
    void setScrollPosition(float x, float y);
    void setVisible(bool visible, bool notify = true);
    void dispatchHistoryEvents(bool popState, bool hashChanged);
    void editTextInput(u32 session, u32 revision, StringView value, u32 start, u32 end, bool finish, bool submit);

private:
    friend class Page;
    class Sheet;
    class ImageLoad;
    class ScriptLoad;
    class Frame;
    friend class Sheet;
    friend class ImageLoad;
    friend class ScriptLoad;

    struct ImageTiming {
        net::Url url;
        net::ResourceTiming timing;
    };

    struct ElementEvent {
        dom::Element* element;
        image::Image* picture;
        bool success;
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
    const net::Url& scriptOriginUrl() const override { return m_originOverride.isValid() ? m_originOverride : m_url; }
    const net::Url& scriptBaseUrl() const override { return baseUrl(); }
    net::NetworkContext& scriptNetwork() override { return m_network; }
    u32 scriptTraceNavigation() const override { return m_traceNavigation; }
    void scriptInserted(dom::Node* node) override;
    void scriptMutated(dom::Node* node, script::Mutation mutation, const script::AttributeChange* change = nullptr) override;
    bool scriptPresentCanvas(dom::Element* element, u32 width, u32 height, const u8* pixels) override;
    bool scriptFontsLoading() override;
    int scriptFontCheck(StringView font, StringView text, bool load) override;
    i32 scriptFontFace(script::FontFaceCommand command, u32 id, StringView name, StringView value, const u8* data, usize length) override;
    bool scriptMediaAvailable() const override;
    StringView scriptMedia(dom::Element* element, u32 command, StringView source, double value, double extra, double state[7]) override;
    bool scriptCanvasText(dom::Element* element, StringView font, StringView value, StringView direction, bool draw, float strokeWidth, bool serializeFont, script::CanvasText& output) override;
    image::Image* scriptCanvasSource(dom::Element* element) override { return imageFor(element); }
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
        StringView referrerPolicy = {}, script::ScriptHost* entry = nullptr, bool noopener = false) override;
    bool scriptWindowClosed(u32 id) const override { return m_frameTree->m_client.contentWindowClosed(id); }
    u32 scriptOpener(u32, bool) override;
    void scriptWindowAction(u32, u32) override;
    u32 scriptWindowGroup() const override { return windowGroup(); }
    u32 scriptContextId() const override { return m_frameId; }
    StringView scriptReferrer() const override { return StringView(m_referrer.data(), m_referrer.size()); }
    double scriptLastModified() const override { return m_lastModified; }
    StringView scriptServerTiming() const override { return StringView(m_serverTiming.data(), m_serverTiming.size()); }
    bool scriptHasUserActivation() const override;
    void scriptNotifyUserActivation() override;
    StringView scriptWindowName(const StringView* value) override;
    bool scriptOpaqueOrigin() const override { return m_opaqueOrigin; }
    u64 scriptOpaqueOriginId() const override { return m_opaqueOriginId; }
    bool scriptAllowsAuthorCode() const override { return !(m_sandboxFlags & kSandboxScripts); }
    void scriptTouchBlockingChanged() override { m_touchMapDirty = true; }
    bool scriptAllowsForms() const override { return !(m_sandboxFlags & kSandboxForms); }
    bool scriptVisible() const override { return m_visible; }
    bool scriptWriteMarkup(StringView html) override;
    int scriptOpenMarkup(const script::ScriptHost& entry) override;
    usize scriptHistoryLength() const override { return m_client.contentHistoryLength(*this); }
    bool scriptCloseMarkup() override;
    const net::Url& scriptTopOrigin() const override { return m_frameTree->scriptOriginUrl(); }
    bool scriptCrossSiteCookies() const override;
    void scriptAttributeChanged(dom::Element* element, StringView name) override;
    void scriptResizeGeometry(dom::Element* element, double values[9]) override;
    bool scriptElementRect(dom::Element* element, float rect[4]) override;
    void scriptElementRects(dom::Element* element, Vector<float, Pool::Script>& rects) override;
    dom::Node* scriptSelectionLine(dom::Node*, u32&, bool, u32) override;
    dom::Node* scriptCaretAt(float x, float y, u32& offset) override;
    void scriptSelection(dom::Node* first, u32 firstOffset, dom::Node* last, u32 lastOffset) override;
    void scriptTextRects(dom::Node* node, u32 start, u32 end, Vector<float, Pool::Script>& rects) override;
    dom::Element* scriptElementAt(float x, float y) override;
    void scriptElementsAt(float x, float y, Vector<dom::Element*>& elements) override;
    float scriptElementMetric(dom::Element* element, u32 metric) override;
    void scriptElementScrollPosition(dom::Element* element, float& x, float& y) override;
    PlanePoint scriptElementScrollTo(dom::Element* element, float x, float y, script::ScrollBehavior behavior = script::ScrollBehavior::Instant) override;
    bool scriptScrollPortRect(dom::Element* element, PlaneRect& rect, bool toLocal) override;
    dom::Element* scriptFixedScrollScope(dom::Element* element) override;
    void scriptViewport(script::ViewportMetrics& metrics) override;
    bool scriptMatchMedia(StringView query) override;
    void scriptNavigate(const net::Url& url, bool replace) override;
    void scriptReload() override;
    void scriptHistory(i32 delta) override;
    bool scriptPushState(const net::Url& url, bool replace) override;
    StringView scriptUserAgent() override { return m_network.userAgent; }
    void scriptRenderingTick() override;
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
    bool scriptComputedStyle(dom::Element* element, StringView property, StringView pseudo, Vector<char>& output) override;
    void scriptScrollTo(float x, float y, script::ScrollBehavior behavior = script::ScrollBehavior::Instant) override;
    void scriptScrollPosition(float& x, float& y) override;
    bool scriptImage(dom::Element* element, script::ImageMetrics& metrics) override;
    bool scriptPendingActivity(dom::Element* element) override;
    void scriptSubmit(const net::Url& url, StringView body, StringView contentType) override;
    bool scriptDialog(script::DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result) override;
    void scriptFocus(dom::Element* element, bool focused) override;
    void scriptSelectionChanged(dom::Element* element) override;
    u32 scriptSheetState(dom::Node*, bool*, bool) override;
    int scriptStyleSheet(dom::Node* node, bool write, StringView text, Vector<char>& output) override;
    const net::NavigationTiming& scriptNavigationTiming() const override { return m_navigationTiming; }
    void scriptModuleChanged() override { scheduleScriptTask(); }
    void scriptAdoptStyleSheets(const u32* ids, const StringView* sources, dom::Node* const* scopes, usize count) override;
    void publishTextInput();

    Frame* frameFor(dom::Element* element) const;
    Frame* findFrame(u32 id) const;
    bool sharesOrigin(const Content&) const;
    bool canNavigate(const Content* target, const Content* parent, bool userActivated) const;
    bool navigateExisting(u32 id, const net::Url& url, bool replace, bool userActivated, StringView policy);
    Frame* findNamedFrame(StringView name);
    Content* touchTarget(TouchInput& input, dom::Node*& target);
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
    void endTouchScroll(const GestureScrollTarget& target);
    bool delegatePan(const TouchInput& point, float slop);
    static void touchMomentum(void* context);
    void stopTouchMomentum();
    static void scrollAnimationTick(void* context);
    void applyElementScroll(dom::Element* element, float x, float y);
    void applyViewportScroll(float x, float y);
    bool scheduleSmoothScroll(dom::Element* element, float fromX, float fromY, float x, float y, script::ScrollBehavior behavior);
    u16 frameSandboxFlags(dom::Element* element) const;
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
    void frameChanged(dom::Element* element);
    void focusFrame();

    void discover();
    void discoverThrough(dom::Element* script);
    bool advanceParser(usize leave = 0, bool writing = false);
    bool parserBlockedByStyles();
    void discoverElement(dom::Element* element, bool dynamic);
    void addInlineSheet(dom::Element* element);
    void addLinkedSheet(dom::Element* element);
    void preloadModule(dom::Element* element);
    void refreshXmlSheets();
    Sheet* sheetFor(dom::Node* node) const;
    Sheet* sheetFor(dom::Element* element) const { return sheetFor(dom::asNode(element)); }
    Sheet* createSheet(Sheet* parent, const css::MediaQueryList* media, Atom layer, dom::Node* owner);
    void destroySheet(Sheet* sheet);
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
        MediaDownload* download { nullptr };
        bool fromFile { false };
        bool completeNotified { false };
        bool playRequested { false };
        bool muted { false };
        double volume { 1 };
        double playbackRate { 1 };
        double seekTo { -1 };
    };
    void destroyMediaPlayer(MediaPlayer& player);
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
        Ref<text::FontFace> face;
        ScriptFont* script { nullptr };
        bool pending { false };
    };
    FontLoad* fontLoad(net::Url url);
    ScriptFont* scriptFont(u32 id);
    bool advanceScriptFont(ScriptFont& font);
    void scriptFontChanged(ScriptFont& font);
    void collectScriptFonts();
    void collectWebFonts(const css::StyleSheet& sheet, const net::Url& url, const css::MediaEnvironment& environment);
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
    void collectEntries(const Vector<Sheet*, Pool::Style>& sheets, Vector<style::SheetEntry, Pool::Style>& entries, const css::MediaEnvironment& environment, dom::Node* treeScope = nullptr);
    void collectText(dom::Node* node, Vector<char, Pool::Dom>& output) const;
    void addImage(dom::Element* element, bool resume = false);
    bool shouldLazyLoad(dom::Element* element) const;
    void refreshImages();
    void resumeLazyImages();
    bool imagesBlockLoad() const;
    ImageLoad* findImage(const net::Url& url, const net::LoadOptions& options) const;
    StringView chooseImageSource(dom::Element* element) const;
    image::Image* loadImage(const net::Url& url, dom::Element* element, bool mask = false);
    void loadStyleImages();
    void imageChanged(bool layoutAffected);
    void imageFinished(ImageLoad& load);
    void relayout();
    void restyle();
    void layoutUpdated();
    void clampScrollPosition(const layout::Box* box, float& x, float& y);
    void finishAnimationUpdate();
    void scheduleAnimationTick();
    void sampleIndependentAnimations(dom::Element* element);
    void ensureLayout();
    void ensureStyle();
    void refreshDeferredFormState();
    void updateStyleInputs(const css::MediaEnvironment& environment);
    void layoutChanged() { m_document.invalidateLayoutTree(); m_resolver.invalidateAll("layout"); styleChanged(); }
    void invalidateMutationStyle(dom::Node* node, script::Mutation mutation, const script::AttributeChange* change);
    void styleChanged()
    {
        m_needsLayout = true;
        m_styleInputsDirty = true;
        m_styleCurrent = false;
    }
    void elementStyleChanged() { m_needsStyleUpdate = true; m_styleCurrent = false; }
    void paint();
    bool defersRendering();
    void invalidate(u32 delay);
    static void invalidationFired(void* self);
    static void cssAnimationTick(void* self);
    float layoutViewportWidth() const;
    css::MediaEnvironment mediaEnvironment() const;
    bool isConnected(dom::Node* node) const;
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
    u32 m_textInputRevision { 0 };
    bool m_userEdited { false };
    net::Url m_url;
    net::Url m_base;
    net::Url m_frameBase;
    net::Url m_originOverride;
    Content* m_embedder { nullptr };
    Content* m_focusedFrame { nullptr };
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
        kSandboxPopups = 128, kSandboxPropagate = 256,
    };
    u16 m_sandboxFlags { 0 };
    net::OpenerPolicy m_openerPolicy { net::OpenerPolicy::UnsafeNone };
    bool m_opaqueOrigin { false };
    u64 m_opaqueOriginId { 0 };
    bool m_unloaded { false };
    bool m_miniAppBridge { false };
    u32 m_frameId { 0 };
    bool m_frameResized { false };
    bool m_colorSchemeChanged { false };
    bool m_frameGeometryChanged { false };
    AtomTable m_atoms;
    dom::Document m_document;
    style::StyleResolver m_resolver;
    layout::LayoutEngine m_layout;
    Ref<paint::DisplayList> m_displayList;
    paint::PaintCache m_paintCache;
    Arena m_arena;
    Vector<Sheet*, Pool::Style> m_sheets;
    Vector<Sheet*, Pool::Style> m_allSheets;
    u32 m_nextSheetId { 0 };
    Vector<css::StyleSheet*, Pool::Style> m_retiredSheets;
    struct ConstructedSheet {
        u32 id;
        css::StyleSheet* sheet;
        Vector<char, Pool::Style> source;
    };
    Vector<ConstructedSheet, Pool::Style> m_constructedSheets;
    struct AdoptedSheet {
        u32 id;
        dom::Node* scope;
    };
    Vector<AdoptedSheet, Pool::Style> m_adoptedSheets;
    net::NavigationTiming m_navigationTiming;
    Vector<ImageLoad*, Pool::Image> m_imageLoads;
    struct StyleImage {
        Vector<char, Pool::Image> source;
        Ref<image::Image> image;
        u32 next;
        bool mask;
    };
    mutable Vector<StyleImage, Pool::Image> m_styleImages;
    mutable HashMap<u32, u32, DefaultHash<u32>, Pool::Image> m_styleImageIndex;
    usize m_requestedStyleImages { 0 };
    Vector<ScriptLoad*, Pool::Script> m_scriptLoads;
    HashMap<void*, u8, DefaultHash<void*>, Pool::Script> m_startedScripts;
    Vector<ElementEvent, Pool::Script> m_elementEvents;
    Vector<ImageTiming, Pool::Image> m_imageTimings;
    Vector<dom::Element*, Pool::Dom> m_scrolledElements;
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
    HashMap<void*, Ref<image::Image>, DefaultHash<void*>, Pool::Image> m_canvasImages;
    usize m_canvasPixels { 0 };
    Screen m_screen;
    net::TimerId m_invalidationTimer;
    u64 m_invalidationDeadline { 0 };
    net::TimerId m_scriptTimer;
    paint::TextSelection m_pageSelection {};
    bool m_visible { true };
    Vector<char, Pool::Dom> m_charset;
    Vector<char, Pool::Dom> m_title;
    Vector<char, Pool::Dom> m_referrer;
    double m_lastModified { __builtin_nan("") };
    Vector<char, Pool::Dom> m_serverTiming;
    net::ReferrerPolicy m_documentReferrerPolicy { net::ReferrerPolicy::StrictOriginWhenCrossOrigin };
    u64 m_userActivationUntil { 0 };
    ViewportDescription m_viewport;
    ViewportGeometry m_geometry {};
    u32 m_canvasColor { 0xffffffffu };
    u32 m_pendingSheets { 0 };
    Vector<char, Pool::Style> m_preferredStyleSet;
    u32 m_pendingImages { 0 };
    u32 m_documentId;
    u32 m_traceNavigation;
    const bool m_compositeFixed;
    float m_scrollX { 0 };
    float m_scrollY { 0 };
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
    bool m_scrollPaintPending { false };
    bool m_refreshImages { true };
    bool m_needsPaint { false };
    u32 m_unfinishedTask { 0 };
    bool m_contentShown { false };
    bool m_scrollNeedsPaint { false };
    u64 m_renderingDeferredSince { 0 };
    bool m_contentLoaded { false };
    bool m_windowLoaded { false };
    bool m_runningScripts { false };
};

}
