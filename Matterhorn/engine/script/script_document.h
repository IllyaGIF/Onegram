#pragma once

#include "net/websocket.h"

#include "base/hash_map.h"
#include "base/plane_transform.h"
#include "dom/document.h"
#include "net/resource_loader.h"
#include "net/navigation_timing.h"
#include "page/touch_input.h"
#include "script/script_compiler.h"
#include "script/script_runtime.h"
#include <lexbor/html/parser.h>

struct FT_LibraryRec_;

namespace mh::image { class Image; }

namespace mh::style { struct AnimationEvent; struct AnimationInfo; struct AnimationTiming; struct AnimationFrameInput; struct AnimationStyleValue; enum class AnimationAction : u8; }

namespace mh::script {

enum class DialogKind : u8 {
    Alert,
    Confirm,
    Prompt,
    Copy,
    Paste,
    OfferCopy,
};

enum class ScrollBehavior : u8 { Auto, Instant, Smooth };
enum class ImageState : u8 {
    Loading,
    Broken,
    Complete,
};

struct ImageMetrics {
    u32 width;
    u32 height;
    ImageState state;
    StringView source;
};

struct ViewportMetrics {
    float width;
    float height;
    float pixelRatio;
    float screenWidth;
    float screenHeight;
};

struct CanvasText {
    float width { 0 };
    float left { 0 };
    float right { 0 };
    float top { 0 };
    float bottom { 0 };
    float ascent { 0 };
    float descent { 0 };
    bool rtl { false };
    i32 maskLeft { 0 };
    i32 maskTop { 0 };
    i32 maskWidth { 0 };
    i32 maskHeight { 0 };
    Vector<char> font;
    Vector<u8, Pool::Script> mask;
};

class ScriptDocument;

enum class FontFaceCommand : u8 {
    Create,
    Descriptor,
    Source,
    Fail,
    Status,
    Load,
    Member,
    Release,
};

enum class Mutation : u8 {
    Document,
    Attribute,
    FormControl,
    InlineStyle,
    ClassAttribute,
    Insertion,
    Removal,
    Children,
};

struct AttributeChange {
    StringView name;
    const Atom* previousClasses;
    u32 previousClassCount;
};

class ScriptHost {
public:
    virtual dom::Document& scriptDocument() = 0;
    virtual StringView scriptContentType() const = 0;
    virtual const net::Url& scriptUrl() const = 0;
    virtual const net::Url& scriptOriginUrl() const = 0;
    virtual const net::Url& scriptBaseUrl() const = 0;
    virtual net::NetworkContext& scriptNetwork() = 0;
    virtual u32 scriptTraceNavigation() const = 0;
    virtual void scriptInserted(dom::Node* node) = 0;
    virtual void scriptWillDetach(dom::Node*) = 0;
    virtual void scriptWillRemove(dom::Node*) = 0;
    virtual void scriptMutated(dom::Node* node, Mutation mutation, const AttributeChange* change = nullptr) = 0;
    virtual bool scriptPresentCanvas(dom::Element* element, u32 width, u32 height, const u8* pixels) = 0;
    virtual bool scriptFontsLoading() = 0;
    virtual int scriptFontCheck(StringView font, StringView text, bool load) = 0;
    virtual i32 scriptFontFace(FontFaceCommand command, u32 id, StringView name, StringView value, const u8* data, usize length) = 0;
    virtual bool scriptMediaAvailable() const = 0;
    virtual StringView scriptMedia(dom::Element* element, u32 command, StringView source, double value, double extra, double state[7]) = 0;
    virtual bool scriptCanvasText(dom::Element* element, StringView font, StringView value, StringView direction, bool draw, float strokeWidth, bool serializeFont, CanvasText& output) = 0;
    virtual image::Image* scriptCanvasSource(dom::Element* element) = 0;
    virtual u32 scriptFrameId(dom::Element* element) = 0;
    virtual u32 scriptNamedChild(StringView name, u32 parent) = 0;
    virtual ScriptDocument* scriptFrameWindow(u32 id, bool& attached) = 0;
    virtual bool scriptBroadcastActive() const = 0;
    virtual void scriptMiniAppEvent(StringView, StringView) {}
    virtual bool scriptFrameRelations(u32 id, u32& parent, Vector<u32, Pool::Script>& children) const = 0;
    virtual bool scriptNavigateFrame(u32 id, const net::Url& url, bool replace) = 0;
    virtual bool scriptCanNavigateFrame(u32 id) const = 0;
    virtual bool scriptOpenWindow(StringView target, const net::Url* url, u32& id, bool userActivated,
        StringView referrerPolicy, ScriptHost* entry, bool noopener) = 0;
    virtual u32 scriptContextId() const = 0;
    virtual u32 scriptWindowGroup() const = 0;
    virtual bool scriptWindowClosed(u32) const = 0;
    virtual u32 scriptOpener(u32, bool) = 0;
    virtual void scriptWindowAction(u32, u32) = 0;
    virtual StringView scriptReferrer() const = 0;
    virtual double scriptLastModified() const = 0;
    virtual StringView scriptServerTiming() const = 0;
    virtual bool scriptHasUserActivation() const = 0;
    virtual void scriptNotifyUserActivation() = 0;
    virtual StringView scriptWindowName(const StringView* value) = 0;
    virtual bool scriptOpaqueOrigin() const = 0;
    virtual u64 scriptOpaqueOriginId() const = 0;
    virtual bool scriptAllowsAuthorCode() const = 0;
    virtual void scriptTouchBlockingChanged() = 0;
    virtual bool scriptAllowsForms() const = 0;
    virtual bool scriptVisible() const = 0;
    virtual bool scriptWriteMarkup(StringView html) = 0;
    virtual int scriptOpenMarkup(const ScriptHost& entry) = 0;
    virtual bool scriptCloseMarkup() = 0;
    virtual const net::Url& scriptTopOrigin() const = 0;
    virtual bool scriptCrossSiteCookies() const = 0;
    virtual void scriptAttributeChanged(dom::Element* element, StringView name) = 0;
    virtual void scriptResizeGeometry(dom::Element* element, double values[9]) = 0;
    virtual bool scriptElementRect(dom::Element* element, float rect[4]) = 0;
    virtual void scriptElementRects(dom::Element* element, Vector<float, Pool::Script>& rects) = 0;
    virtual dom::Node* scriptSelectionLine(dom::Node*, u32&, bool, u32) = 0;
    virtual dom::Node* scriptCaretAt(float x, float y, u32& offset) = 0;
    virtual void scriptSelection(dom::Node* first, u32 firstOffset, dom::Node* last, u32 lastOffset) = 0;
    virtual void scriptTextRects(dom::Node* node, u32 start, u32 end, Vector<float, Pool::Script>& rects) = 0;
    virtual dom::Element* scriptElementAt(float x, float y) = 0;
    virtual void scriptElementsAt(float x, float y, Vector<dom::Element*>& elements) = 0;
    virtual float scriptElementMetric(dom::Element* element, u32 metric) = 0;
    virtual void scriptElementScrollPosition(dom::Element* element, float& x, float& y) = 0;
    virtual PlanePoint scriptElementScrollTo(dom::Element* element, float x, float y, ScrollBehavior behavior) = 0;
    virtual bool scriptScrollPortRect(dom::Element* element, PlaneRect& rect, bool toLocal) = 0;
    virtual dom::Element* scriptFixedScrollScope(dom::Element* element) = 0;
    virtual void scriptViewport(ViewportMetrics& metrics) = 0;
    virtual bool scriptMatchMedia(StringView query) = 0;
    virtual void scriptNavigate(const net::Url& url, bool replace) = 0;
    virtual void scriptReload() = 0;
    virtual void scriptHistory(i32 delta) = 0;
    virtual usize scriptHistoryLength() const = 0;
    virtual bool scriptPushState(const net::Url& url, bool replace) = 0;
    virtual StringView scriptUserAgent() = 0;
    virtual bool scriptComputedStyle(dom::Element* element, StringView property, StringView pseudo, Vector<char>& output) = 0;
    virtual void scriptRenderingTick() = 0;
    virtual double scriptAnimationClock() const = 0;
    virtual u32 scriptCreateAnimation() = 0;
    virtual u32 scriptCommitAnimation(u32, Vector<style::AnimationStyleValue, Pool::Script>&, Arena&) = 0;
    virtual bool scriptConfigureAnimation(u32, dom::Element*, const style::AnimationTiming&, StringView easing,
        StringView composition, StringView pseudo, const style::AnimationFrameInput*, u32 count, bool updateKeyframes, bool iterationAccumulate) = 0;
    virtual void scriptAnimationKeyframes(u32, Vector<style::AnimationFrameInput, Pool::Script>&, Arena&) = 0;
    virtual void scriptAnimations(dom::Node*, bool subtree, Vector<u32, Pool::Script>&) = 0;
    virtual bool scriptAnimationInfo(u32, style::AnimationInfo&) const = 0;
    virtual bool scriptAnimationAction(u32, style::AnimationAction, double, dom::Element*) = 0;
    virtual void scriptScrollTo(float x, float y, ScrollBehavior behavior) = 0;
    virtual void scriptScrollPosition(float& x, float& y) = 0;
    virtual bool scriptImage(dom::Element* element, ImageMetrics& metrics) = 0;
    virtual bool scriptPendingActivity(dom::Element* element) = 0;
    virtual void scriptSubmit(const net::Url& url, StringView body, StringView contentType) = 0;
    virtual bool scriptDialog(DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result) = 0;
    virtual void scriptFocus(dom::Element* element, bool focused) = 0;
    virtual void scriptSelectionChanged(dom::Element* element) = 0;
    virtual u32 scriptSheetState(dom::Node*, bool*, bool) = 0;
    virtual int scriptStyleSheet(dom::Node* node, bool write, StringView text, Vector<char>& output) = 0;
    virtual const net::NavigationTiming& scriptNavigationTiming() const = 0;
    virtual void scriptModuleChanged() = 0;
    virtual void scriptAdoptStyleSheets(const u32* ids, const StringView* sources, dom::Node* const* scopes, usize count) = 0;

protected:
    ~ScriptHost() = default;
};

class ScriptDocument final : private net::RealtimeHost {
public:
    ScriptDocument(ScriptRuntime& runtime, ScriptHost& host);
    ~ScriptDocument();
    static void trackPromiseRejection(JSContext* context, JSValueConst promise, JSValueConst reason, bool handled, void*);

    ScriptDocument(const ScriptDocument&) = delete;
    ScriptDocument& operator=(const ScriptDocument&) = delete;

    bool isValid() const { return m_context != nullptr; }
    const void* mediaSessionOwner() const { return m_context; }
    void installMiniAppBridge();
    void receiveMiniAppEvent(StringView name, StringView json);
    static constexpr usize kMaxMiniAppEventName = 96;
    static constexpr usize kMaxMiniAppEventPayload = 64 * 1024;

    void evaluate(StringView source, StringView url, dom::Element* script);
    void evaluate(const PreparedScript& prepared, StringView url, dom::Element* script);
    Ref<PreparedScript> prepareClassic(StringView source, StringView url, bool cacheable);
    bool compileInBackground(PreparedScript& script, net::Task completed, void* context, bool urgent);
    void replaceHost(ScriptHost&);
    void configureFrame(ScriptDocument& parent, ScriptDocument& top, dom::Element* frame, u32 id);
    void documentLoaded();
    void windowLoaded();
    void navigationTimingReady();
    void resourceTiming(const net::Url&, const net::ResourceTiming&, StringView initiator);
    bool dispatchEvent(dom::Node* target, const char* type, bool bubbles, bool cancelable);
    bool dispatchWindowEvent(const char* type);
    void notifyAnimationFinished(u32 animation);
    void dispatchAnimationEvent(const style::AnimationEvent& event, StringView name);
    bool hasWrapper(dom::Node* node) const { return m_wrappers.contains(node); }
    bool windowBlocksTouch() const { return m_windowBlocksTouch; }
    void touchBlockers(Vector<dom::Node*>& nodes) const;
    void geometryChanged();
    bool hasDeferredFormState() const { return m_deferredFormState; }
    void clearDeferredFormState() { m_deferredFormState = false; }
    void fontFacesChanged(const u32* changes, usize count);
    void afterTask();
    bool controlAction(dom::Element* element, const char* action, StringView value = StringView());
    bool dispatchTouch(page::TouchPhase phase, const page::TouchInput* contacts, dom::Node* const* targets, usize count, bool cancelable);
    void parserInserted(dom::Element* element);
    int moduleControl(dom::Element* element, const char* action, StringView source = {}, StringView url = {}, StringView base = {}, bool credentials = false, bool cacheable = false);

    static constexpr usize kMaximumResponse = 0x7fffffffu;

private:
    net::NetworkContext& realtimeNetwork() override { return m_host->scriptNetwork(); }
    const net::Url& realtimeBaseUrl() const override { return m_host->scriptBaseUrl(); }
    const net::Url& realtimeOriginUrl() const override { return m_host->scriptOriginUrl(); }
    void realtimeAfterCallback() override { afterTask(); }

    struct Timer {
        ScriptDocument* owner;
        u32 id;
        net::TimerId timer;
        JSValue callback;
        u32 interval;
        bool repeat;
        bool running;
        bool cancelled;
    };

    class Request;
    class WorkerLoad;
    static JSValue callWindowMessage(JSContext*, JSValueConst, int, JSValueConst*, int, JSValueConst*);
    static JSValue postWindowMessage(JSContext*, JSValueConst, int, JSValueConst*);
    static void deliverWindowMessage(void*);
    friend class ScriptRuntime;
    struct Wrapper {
        JSValue object;
        JSValue keeper { JS_UNDEFINED };
        dom::Node* nextMember { nullptr };
        bool groupRoot { false };
        bool pinned { false };
        bool blocksTouch { false };
    };
    static void groupWrappers(ScriptRuntime&);
    static void markWrapper(JSRuntime*, JSValueConst, JS_MarkFunc*);
    static void finalizeWrapper(JSRuntime*, JSValue);
    static ScriptDocument* wrapperOwner(ScriptRuntime&, dom::Node*, JSValueConst);
    static dom::Node* wrapperGroupRoot(dom::Node*);
    void groupDetachedWrappers();
    void releaseWrapper(dom::Node*);
    WebStorageArea* storageArea(bool session, StringView origin, bool load);
    static void releaseWindowMessage(WindowMessage*);
    static void discardWindowMessages(ScriptRuntime&);

    bool broadcastActive();
    JSValue openBroadcast(JSValueConst name, JSValueConst callback);
    JSValue postBroadcast(u32 id, JSValueConst name, JSValueConst graph);
    void closeBroadcast(u32 id);
    static void deliverBroadcast(void*);
    static void releaseBroadcastDelivery(ScriptRuntime&, BroadcastDelivery*);
    static void scheduleBroadcast(ScriptRuntime&);

    void destroyWorker(WorkerLoad* worker);

    struct CompiledModule {
        Vector<char> name;
        JSValue code { JS_UNDEFINED };
    };

    struct ModulePreparation {
        ScriptDocument* owner { nullptr };
        Vector<char> name;
        Ref<PreparedScript> script;
        JSValue callback { JS_UNDEFINED };
    };

    friend class Request;
    static JSValue proxyCall(JSContext*, JSValueConst, int, JSValueConst*, int);
    JSValue windowProxy(u32);

    static JSValue postMiniAppEvent(JSContext*, JSValueConst, int, JSValueConst*);
    static JSValue nativeCall(JSContext* context, JSValueConst self, int count, JSValueConst* arguments, int magic);
    static u32 resolveFormState(void* context, dom::Element* element);
    static dom::Element* parserElement(void*, dom::Element*, StringView, bool, lxb_html_token_t*);
    JSValue call(int operation, int count, JSValueConst* arguments);
    JSValue paintCanvas(int operation, int count, JSValueConst* arguments);
    JSValue resampleCanvas(int count, JSValueConst* arguments);
    JSValue wrap(dom::Node* node);
    dom::Node* ownerDocument(dom::Node* node);
    void assignDocument(dom::Node* node, dom::Node* owner, bool parsed = false);
    lxb_html_document_t* newInertDocument();
    lxb_html_document_t* inertDocumentFor(dom::Node* node);
    ScriptDocument* entryDocument();
    lxb_html_parser_t* inertParser();
    dom::Node* cloneTree(dom::Node* node, dom::Node* owner, bool deep);
    dom::Node* unwrap(JSValueConst value) const;
    JSValue string(StringView text);
    void attributeChanged(dom::Element* element, StringView name, bool noNamespace);
    bool text(JSValueConst value, Vector<char>& output);
    bool plainProperty(JSValueConst object, const char* name, JSValue& output);
    void describe(JSValueConst value, Vector<char>& output);
    JSValue readDescendants(dom::Node* node, int operation, int count, JSValueConst* arguments);
    JSValue query(dom::Node* root, StringView selector, bool all, bool matchOnly);
    JSValue setTimer(JSValueConst callback, u32 delay, bool repeat);
    void clearTimer(u32 id);
    static void timerFired(void* context);
    void fireTimer(Timer& timer);
    void destroyRequest(Request* request);
    JSValue startRequest(int count, JSValueConst* arguments);
    void loadRequest(Request& request, const net::Url& url, net::LoadOptions& options, int count, JSValueConst* arguments);
    bool requestResponse(Request& request, JSValue (&values)[6], net::NetError error);
    void requestFinished(Request& request, net::NetError error);
    static ScriptSource classicSource(StringView source, StringView url);
    void evaluate(const ScriptSource& source, const PreparedScript* prepared, StringView url, dom::Element* script);
    void identifyScript(ScriptSource& source, bool cacheable);
    Ref<PreparedScript> prepareScript(ScriptSource&& source, bool cacheable);
    JSValue readPreparedScript(const PreparedScript& script);
#if defined(__APPLE__)
    void storeCachedScript(const ScriptSource& source, const u8 (&tag)[32], const u8* bytes, usize size);
    JSValue readCachedScript(const ScriptSource& source);
#endif
    JSValue compileScript(const ScriptSource& source, const PreparedScript* prepared);
    ModulePreparation* modulePreparation(StringView name);
    void destroyModulePreparation(ModulePreparation* preparation);
    static void modulePrepared(void* context);
    void report(const char* origin);
    void mutated(dom::Node* node, Mutation mutation);
    bool isConnected(dom::Node* node);
    bool callDispatcher(JSValueConst target, const char* type, bool bubbles, bool cancelable,
        StringView animationName = {}, double seconds = 0, StringView pseudo = {}, u32 animation = 0, u32 animationEventKind = 0, double animationTimelineTime = 0);
    static char* normalizeModule(JSContext*, const char* base, const char* name, void*);
    static JSModuleDef* loadModule(JSContext*, const char* name, void*);
    static JSValue importModule(JSContext*, const char* base, const char* name, JSValueConst attributes);
    static JSValue resolveImportMeta(JSContext*, JSValueConst, int, JSValueConst*, int, JSValueConst*);

    ScriptRuntime& m_runtime;
    ScriptHost* m_host;
    u64 m_timeOrigin;
    double m_epochTimeOrigin;
    JSContext* m_context { nullptr };
    FT_LibraryRec_* m_canvasStrokeLibrary { nullptr };
    int m_idbLock { -1 };
    Vector<int, Pool::Script> m_idbConnections;
    JSValue m_storageReceiver { JS_UNDEFINED };
    WebStorageArea* m_localStorage { nullptr };
    Vector<char, Pool::Network> m_localStorageOrigin;
    struct Rejection {
        JSValue promise;
        JSValue reason;
        bool handled;
    };
    static void reportRejections(void*);
    Vector<Rejection, Pool::Script> m_rejections;
    net::TimerId m_rejectionTimer;
    JSValue m_rejectionHandler { JS_UNDEFINED };
    JSValue m_dispatcher { JS_UNDEFINED };
    JSValue m_performanceRecord { JS_UNDEFINED };
    JSValue m_prototypeFor { JS_UNDEFINED };
    JSValue m_setCurrentScript { JS_UNDEFINED };
    JSValue m_formState { JS_UNDEFINED };
    JSValue m_touchDispatcher { JS_UNDEFINED };
    JSValue m_customElement { JS_UNDEFINED };
    u32 m_dynamicMarkupDepth { 0 };
    bool m_resolvingFormState { false };
    bool m_deferredFormState { false };
    JSValue m_geometryChanged { JS_UNDEFINED };
    JSValue m_fontFacesChanged { JS_UNDEFINED };
    JSValue m_documentBinding { JS_UNDEFINED };
    JSValue m_controlAction { JS_UNDEFINED };
    JSValue m_moduleControl { JS_UNDEFINED };
    JSValue m_moduleResolve { JS_UNDEFINED };
    JSValue m_moduleImport { JS_UNDEFINED };
    bool sharesOrigin(const ScriptDocument& other) const;
    JSValue windowView(u32 id);
    u32 m_frameId { 0 };
    JSValue m_frameProxy { JS_UNDEFINED };
    JSValue m_frameBinding { JS_UNDEFINED };
    JSValue m_window { JS_UNDEFINED };
    JSValue m_prepareWindowMessage { JS_UNDEFINED };
    JSValue m_receiveWindowMessage { JS_UNDEFINED };
    JSValue m_windowMessageException { JS_UNDEFINED };
    JSValue m_errorStackGetter { JS_UNDEFINED };

    Vector<CompiledModule, Pool::Script> m_modules;
    Vector<ModulePreparation*, Pool::Script> m_modulePreparations;
    HashMap<StringView, usize, DefaultHash<StringView>, Pool::Script> m_moduleIndices;
    HashMap<void*, Wrapper, DefaultHash<void*>, Pool::Script> m_wrappers;
    bool m_windowBlocksTouch { false };
    Vector<JSValue, Pool::Script> m_releasedValues;
    HashMap<dom::Node*, dom::Node*, DefaultHash<dom::Node*>, Pool::Script> m_nodeDocuments;
    HashMap<dom::Node*, uintptr_t, DefaultHash<dom::Node*>, Pool::Script> m_attachedAttributeNames;
    Vector<lxb_html_document_t*, Pool::Script> m_inertDocuments;
    lxb_html_parser_t* m_inertParser { nullptr };
    Vector<Timer*, Pool::Script> m_timers;
    Vector<Request*, Pool::Script> m_requests;
    Vector<WorkerLoad*, Pool::Script> m_workers;
    u32 m_nextWorker { 1 };
    u32 m_nextTimer { 1 };
    u32 m_collectionReads { 0 };
    u64 m_collectionMicroseconds { 0 };
    u32 m_nextRequest { 1 };
};

}
