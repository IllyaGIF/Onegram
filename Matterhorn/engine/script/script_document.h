#pragma once

#include "device/device_binding.h"
#include "script/idb_store.h"
#include "script/canvas_queue.h"
#include "net/websocket.h"

#include "base/hash_map.h"
#include "base/ref.h"
#include "base/plane_transform.h"
#include "dom/document.h"
#include "dom/identified_elements.h"
#include "net/resource_loader.h"
#include "net/navigation_timing.h"
#include "page/choice_list.h"
#include "page/file_choice.h"
#include "page/touch_input.h"
#include "script/script_compiler.h"
#include "script/script_runtime.h"
#include "script/selector_query.h"
#include <lexbor/html/parser.h>


namespace mh::image { class Image; }
namespace mh::media { struct Track; }
namespace mh::webgl { struct Host; }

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
enum class ScrollAlignment : u8 { Start, Center, End, Nearest, CenterIfNeeded };
struct RevealOptions {
    ScrollAlignment block { ScrollAlignment::Start };
    ScrollAlignment inlineAxis { ScrollAlignment::Nearest };
    ScrollBehavior behavior { ScrollBehavior::Auto };
    bool nearestContainer { false };
    bool parentFrames { true };
    bool foreignFrames { false };
};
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
    u8 orientation;
    u16 orientationAngle;
};

struct VisualViewport {
    float scale { 0 };
    float width { 0 };
    float height { 0 };

    bool operator==(const VisualViewport& other) const { return scale == other.scale && width == other.width && height == other.height; }
};

enum class TextDirection : u8 { LeftToRight, RightToLeft, Inherited, Count };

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
    CustomState,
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

struct FormBody {
    StringView bytes;
    StringView contentType;
};

class ScriptHost {
public:
    virtual dom::Document& scriptDocument() = 0;
    virtual StringView scriptContentType() const = 0;
    virtual const net::Url& scriptUrl() const = 0;
    virtual net::ReferrerPolicy scriptReferrerPolicy() const = 0;
    virtual const net::Url& scriptOriginUrl() const = 0;
    virtual const net::Url& scriptBaseUrl() const = 0;
    virtual net::NetworkContext& scriptNetwork() = 0;
    virtual net::LoadGroup* scriptLoadGroup() = 0;
    virtual u32 scriptTraceNavigation() const = 0;
    virtual void scriptInserted(dom::Node* node) = 0;
    virtual void takeInsertedElements(Vector<dom::Node*, Pool::Script>& scripts) = 0;
    virtual void runInsertedElement(dom::Element* element) = 0;
    virtual void scriptWillDetach(dom::Node*) = 0;
    virtual void scriptWillRemove(dom::Node*) = 0;
    virtual void scriptMutated(dom::Node* node, Mutation mutation, const AttributeChange* change = nullptr) = 0;
    virtual bool scriptPresentCanvas(dom::Element* element, Ref<image::Image>&& picture) = 0;
    virtual bool scriptFontsLoading() = 0;
    virtual int scriptFontCheck(StringView font, StringView text, bool load) = 0;
    virtual i32 scriptFontFace(FontFaceCommand command, u32 id, StringView name, StringView value, const u8* data, usize length) = 0;
    virtual bool scriptMediaAvailable() const = 0;
    virtual bool scriptMediaPlays(StringView type, StringView codecs) const = 0;
    virtual StringView scriptMedia(dom::Element* element, u32 command, StringView source, double value, double extra, double state[10]) = 0;
    virtual void scriptMediaTracks(dom::Element* element, Vector<media::Track>& tracks) = 0;
    virtual void scriptChooseMediaTrack(dom::Element* element, u32 index, bool enabled) = 0;
    virtual u32 scriptCanvasTextState(dom::Element* element, TextDirection direction, bool& rightToLeft) = 0;
    virtual bool scriptCanvasText(dom::Element* element, StringView font, StringView value, bool rightToLeft, bool draw, float strokeWidth, bool serializeFont, CanvasText& output) = 0;
    virtual image::Image* scriptCanvasSource(dom::Element* element) = 0;
    virtual Ref<image::Image> scriptSvgPixels(const image::Image& picture, u32 width, u32 height) = 0;
    virtual u32 scriptFrameId(dom::Element* element) = 0;
    virtual u32 scriptNamedChild(StringView name, u32 parent) = 0;
    virtual ScriptDocument* scriptFrameWindow(u32 id, bool& attached) = 0;
    virtual bool scriptBroadcastActive() const = 0;
    virtual void scriptMiniAppEvent(StringView, StringView) {}
    virtual bool scriptFrameRelations(u32 id, u32& parent, Vector<u32, Pool::Script>& children) const = 0;
    virtual bool scriptNavigateFrame(u32 id, const net::Url& url, bool replace) = 0;
    virtual bool scriptCanNavigateFrame(u32 id) const = 0;
    virtual bool scriptOpenWindow(StringView target, const net::Url* url, u32& id, bool userActivated,
        StringView referrerPolicy, ScriptHost* entry, bool noopener, const FormBody* form = nullptr, bool popup = false) = 0;
    virtual bool scriptDownload(const net::Url& url, StringView name, StringView referrerPolicy) = 0;
    virtual bool scriptIsPopup() const = 0;
    virtual bool scriptDomainSettable(StringView value) const = 0;
    virtual u32 scriptContextId() const = 0;
    virtual u64 scriptWindowGroup() const = 0;
    virtual bool scriptWindowClosed(u32) const = 0;
    virtual u32 scriptOpener(u32, bool) = 0;
    virtual void scriptWindowAction(u32, u32) = 0;
    virtual StringView scriptReferrer() const = 0;
    virtual double scriptLastModified() const = 0;
    virtual StringView scriptServerTiming() const = 0;
    virtual bool scriptHasUserActivation() const = 0;
    virtual void scriptNotifyUserActivation() = 0;
    virtual bool scriptFullscreenAllowed() const = 0;
    virtual bool scriptEnterFullscreen() = 0;
    virtual void scriptLeaveFullscreen() = 0;
    virtual void scriptFullscreenElements(u32 count) = 0;
    virtual device::Access scriptDeviceAccess() const = 0;
    virtual device::FeatureMask scriptDeviceFeatures() const = 0;
    virtual bool scriptDeviceFocused() const = 0;
    virtual StringView scriptWindowName(const StringView* value) = 0;
    virtual bool scriptOpaqueOrigin() const = 0;
    virtual u64 scriptOpaqueOriginId() const = 0;
    virtual bool scriptSecureContext() const = 0;
    virtual bool scriptAllowsAuthorCode() const = 0;
    virtual void scriptTouchBlockingChanged() = 0;
    virtual bool scriptAllowsForms() const = 0;
    virtual bool scriptVisible() const = 0;
    virtual bool scriptThrottlesTimers() const = 0;
    virtual bool scriptWriteMarkup(StringView html) = 0;
    virtual int scriptOpenMarkup(const ScriptHost& entry) = 0;
    virtual bool scriptCloseMarkup() = 0;
    virtual const net::Url& scriptTopOrigin() const = 0;
    virtual bool scriptCrossSiteCookies() const = 0;
    virtual bool scriptUpgradesInsecure() const = 0;
    virtual u32 scriptSession() const = 0;
    virtual const char* scriptPrivateProfile() const = 0;
    virtual bool scriptFrozen() const = 0;
    virtual void scriptAttributeChanged(dom::Element* element, StringView name) = 0;
    virtual void scriptResizeGeometry(dom::Element* element, double values[9]) = 0;
    virtual bool scriptElementRect(dom::Element* element, float rect[4]) = 0;
    virtual void scriptElementRects(dom::Element* element, Vector<float, Pool::Script>& rects) = 0;
    virtual dom::Node* scriptSelectionLine(dom::Node*, u32&, bool, u32) = 0;
    virtual bool scriptSvgTransform(dom::Element* element, PlaneTransform& transform) = 0;
    virtual bool scriptSvgBounds(dom::Element* element, PlaneRect& bounds) = 0;
    virtual dom::Node* scriptCaretAt(float x, float y, u32& offset) = 0;
    virtual void scriptPlaceFieldCaret(dom::Element* element, float x, float y) = 0;
    virtual dom::Node* scriptCaretPosition(float x, float y, u32& offset) = 0;
    virtual void scriptSelection(dom::Node* first, u32 firstOffset, dom::Node* last, u32 lastOffset) = 0;
    virtual void scriptTextRects(dom::Node* node, u32 start, u32 end, Vector<float, Pool::Script>& rects) = 0;
    virtual dom::Element* scriptElementAt(float x, float y) = 0;
    virtual void scriptElementsAt(float x, float y, Vector<dom::Element*>& elements) = 0;
    virtual float scriptElementMetric(dom::Element* element, u32 metric) = 0;
    virtual void scriptElementScrollPosition(dom::Element* element, float& x, float& y) = 0;
    virtual PlanePoint scriptElementScrollTo(dom::Element* element, float x, float y, ScrollBehavior behavior, bool directed) = 0;
    virtual bool scriptScrollPortRect(dom::Element* element, PlaneRect& rect, bool toLocal) = 0;
    virtual bool scriptReveal(dom::Element* element, const RevealOptions& options) = 0;
    virtual dom::Element* scriptOffsetParent(dom::Element* element) = 0;
    virtual void scriptViewport(ViewportMetrics& metrics) = 0;
    virtual void scriptVisualViewport(VisualViewport& viewport) = 0;
    virtual bool scriptMatchMedia(StringView query) = 0;
    virtual void scriptNavigate(const net::Url& url, bool replace) = 0;
    virtual void scriptReload() = 0;
    virtual void scriptHistory(i32 delta) = 0;
    virtual usize scriptHistoryLength() const = 0;
    virtual bool scriptPushState(const net::Url* url, bool replace, Vector<u8>&& state) = 0;
    virtual const Vector<u8>& scriptHistoryState() const = 0;
    virtual u32 scriptHistoryVersion() const = 0;
    virtual void scriptAncestorOrigins(Vector<char>& output) const = 0;
    virtual bool scriptManualScrollRestoration(const bool* value) = 0;
    virtual void scriptStop() = 0;
    virtual bool scriptStarted(dom::Element* element) const = 0;
    virtual StringView scriptUserAgent() = 0;
    virtual bool scriptRenderedText(dom::Element* element, Vector<u16, Pool::Layout>& output) = 0;
    virtual u8 scriptRegisterProperty(StringView name, StringView syntax, bool inherits, const StringView* initial) = 0;
    virtual bool scriptComputedStyle(dom::Element* element, StringView property, StringView pseudo, Vector<char>& output) = 0;
    virtual u64 scriptRenderingTick() = 0;
    virtual double scriptAnimationClock() const = 0;
    virtual u32 scriptCreateAnimation() = 0;
    virtual u32 scriptCommitAnimation(u32, Vector<style::AnimationStyleValue, Pool::Script>&, Arena&) = 0;
    virtual bool scriptConfigureAnimation(u32, dom::Element*, const style::AnimationTiming&, StringView easing,
        StringView composition, StringView pseudo, const style::AnimationFrameInput*, u32 count, bool updateKeyframes, bool iterationAccumulate) = 0;
    virtual void scriptAnimationKeyframes(u32, Vector<style::AnimationFrameInput, Pool::Script>&, Arena&) = 0;
    virtual void scriptAnimations(dom::Node*, bool subtree, Vector<u32, Pool::Script>&) = 0;
    virtual bool scriptAnimationInfo(u32, style::AnimationInfo&) const = 0;
    virtual bool scriptAnimationAction(u32, style::AnimationAction, double, dom::Element*) = 0;
    virtual void scriptScrollTo(float x, float y, ScrollBehavior behavior, bool directed) = 0;
    virtual void scriptScrollPosition(float& x, float& y) = 0;
    virtual bool scriptImage(dom::Element* element, ImageMetrics& metrics) = 0;
    virtual bool scriptPendingActivity(dom::Element* element) = 0;
    virtual bool scriptDialog(DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result) = 0;
    virtual void scriptFocus(dom::Element* element, bool focused, bool visible) = 0;
    virtual void scriptOpenChoices(dom::Element* element, page::ChoiceList&& list) = 0;
    virtual void scriptChooseFiles(dom::Element* element, page::FileRequest&& request) = 0;
    virtual void scriptSelectionChanged(dom::Element* element) = 0;
    virtual u32 scriptSheetState(dom::Node*, bool*, bool) = 0;
    virtual int scriptStyleSheet(dom::Node* node, bool write, StringView text, Vector<char>& output) = 0;
    virtual const net::NavigationTiming& scriptNavigationTiming() const = 0;
    virtual void scriptModuleChanged() = 0;
    virtual void scriptAdoptedSheetsChanged() = 0;
    virtual void scriptAdoptStyleSheets(const u32* ids, const StringView* sources, dom::Node* const* scopes, usize count) = 0;

protected:
    ~ScriptHost() = default;
};

class ScriptDocument final : private net::RealtimeHost, private device::BindingHost {
public:
    ScriptDocument(ScriptRuntime& runtime, ScriptHost& host);
    ~ScriptDocument();
    static void trackPromiseRejection(js::Context* context, js::Value promise, js::Value reason, bool handled);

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
    bool evaluateUrl(StringView source, StringView url, Vector<char>& markup);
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
    void discard();
    void releaseWindow();
    void setFrozen(bool frozen);
    void visibilityChanged();
    void focusedFrameChanged() { deviceActivityChanged(); }
    void dispatchHashChange(StringView from, StringView to);
    void focusElement(dom::Element* element);
    void notifyAnimationFinished(u32 animation);
    void dispatchAnimationEvent(const style::AnimationEvent& event, StringView name);
    bool hasWrapper(dom::Node* node) const { return wrapperFor(node) != nullptr; }
    bool windowBlocksTouch() const { return m_windowBlocksTouch; }
    void touchBlockers(Vector<dom::Node*>& nodes) const;
    void geometryChanged();
    bool hasDeferredFormState() const { return m_deferredFormState; }
    void deliverAdoptedSheets();
    void clearDeferredFormState() { m_deferredFormState = false; }
    void fontFacesChanged(const u32* changes, usize count);
    void afterTask();
    bool controlAction(dom::Element* element, const char* action, StringView value = StringView());
    void filesChosen(dom::Element* element, const Vector<page::ChosenFile>& files);
    bool dispatchTouch(page::TouchPhase phase, const page::TouchInput* contacts, dom::Node* const* targets, usize count, bool cancelable);
    void parserInserted(dom::Element* element);
    bool deliverParserMoves();
    void releaseLocks();
    int moduleControl(dom::Element* element, const char* action, StringView source = {}, StringView url = {}, StringView base = {}, bool credentials = false, bool cacheable = false);

    static constexpr usize kMaximumResponse = 0x7fffffffu;

private:
    net::NetworkContext& realtimeNetwork() override { return m_host->scriptNetwork(); }
    net::LoadGroup* realtimeLoadGroup() override { return m_host->scriptLoadGroup(); }
    const net::Url& realtimeBaseUrl() const override { return m_host->scriptBaseUrl(); }
    const net::Url& realtimeOriginUrl() const override { return m_host->scriptOriginUrl(); }
    const net::Url& realtimeTopOrigin() const override { return m_host->scriptTopOrigin(); }
    bool realtimeOpaqueOrigin() const override { return m_host->scriptOpaqueOrigin(); }
    bool realtimeCrossSiteCookies() const override { return m_host->scriptCrossSiteCookies(); }
    bool realtimeUpgradesInsecure() const override { return m_host->scriptUpgradesInsecure(); }
    void realtimeAfterCallback() override { afterTask(); }

    struct Timer {
        ScriptDocument* owner;
        u32 id;
        net::TimerId timer;
        js::Global callback;
        u32 interval;
        bool repeat;
        bool running;
        bool cancelled;
        bool suspended;
        bool throttled;
        bool deferred;
        bool frame;
        u64 due;
    };

    class Request;
    class WorkerLoad;
    static js::Value callWindowMessage(js::Context*, js::Value, int, js::Value*, int, js::Value*);
    static js::Value postWindowMessage(js::Context*, js::Value, int, js::Value*);
    static void deliverWindowMessage(void*);
    js::Value requestLock(int count, js::Value* arguments);
    js::Value queryLocks();
    void releaseLock(u32 worker, u32 id);
    void releaseWorkerLocks(u32 worker);
    static void settleLocks(LockRequest* const* requests, usize count);
    static void removeLock(ScriptRuntime&, usize index);
    static void notifyLock(LockRequest&, LockNotice);
    static void scheduleLockNotice(ScriptRuntime&);
    static void deliverLockNotice(void*);
    static WindowMessage* createWindowMessage(ScriptDocument& sender, u8* bytes, usize size, bool portPacket);
    js::Value sendPortPacket(int count, js::Value* arguments);
    friend class ScriptRuntime;
    friend class NodeCollection;
    struct Wrapper {
        ScriptDocument* owner;
        dom::Node* node;
        js::Anchor object;
        Wrapper* nextMember { nullptr };
        Wrapper* nextForNode { nullptr };
        Wrapper* previous { nullptr };
        Wrapper* next { nullptr };
        u32 listenerTypes { 0 };
        u8 youngCollections { 0 };
        bool linked { false };
        bool pinned { false };
        bool blocksTouch { false };
        bool customElement { false };
        bool serializedStyle { false };
        bool connectionReported { false };
        u16 elementReactions { 0 };
    };
    MH_ALWAYS_INLINE Wrapper* wrapperFor(const dom::Node* node) const
    {
        auto* wrapper = node ? static_cast<Wrapper*>(node->script) : nullptr;
        while (wrapper && wrapper->owner != this)
            wrapper = wrapper->nextForNode;
        return wrapper;
    }
    static ScriptDocument* wrapperDocument(ScriptRuntime&, js::Value object);
    void addWrapper(Wrapper*, dom::Node*, js::Value object);
    void linkWrapper(Wrapper*, dom::Node*);
    void unlinkWrapper(Wrapper*);
    void destroyWrapper(Wrapper*);
    js::ObjectKind* nodeKind(dom::Node*);
    js::Value nodePrototype(dom::Node*);
    static void groupWrappers(ScriptRuntime&);
    static void collectYoungWrappers(ScriptRuntime&, js::CollectionStage);
    void loosenYoungWrappers();
    void sweepYoungWrappers();
    Wrapper* newWrapper();
    void watchDocument();
    void ignoreDocument();
    void subscribeToNodeRelease();
    void scheduleNodeRelease(dom::Node*);
    void nodeRemoved(dom::Node*);
    bool holdsDetachedTree(const dom::DetachedTree&);
    void forgetDetachedTree(const dom::DetachedTree&);
    static void releaseTimerFired(void*);
    void countOwner(dom::Node* node, dom::Node* owner, isize change);
    void setOwner(dom::Node* node, dom::Node* owner);
    void forgetOwner(dom::Node* node);
    void reportNodeMemory(usize size);
    dom::Node* groupOwner(dom::Node* root) const;
    static bool registerClasses(ScriptRuntime&);
    static void finalizeWrapper(js::Runtime*, void*);
    static dom::Node* wrapperGroupRoot(dom::Node*);
    void groupDetachedWrappers();
    static void releaseNodesDuringScript(ScriptRuntime&);
    void releaseNodesDuringScript();
    void releaseWrapper(Wrapper*);
    void destroyContext();
    void storageKey(Vector<char, Pool::Network>& key) const;
    const char* storageProfile() const;
    bool sharesStorage(const ScriptDocument& other) const;
    static u32 runningSession(ScriptRuntime& runtime);
    WebStorageArea* storageArea(bool session, StringView origin);
    static void releaseWindowMessage(WindowMessage*);
    static void discardWindowMessages(ScriptRuntime&);

    bool broadcastActive();
    js::Value openBroadcast(js::Value name, js::Value callback);
    js::Value postBroadcast(u32 id, js::Value name, js::Value graph);
    void closeBroadcast(u32 id);
    static void deliverBroadcast(void*);
    static void releaseBroadcastDelivery(ScriptRuntime&, BroadcastDelivery*);
    static void scheduleBroadcast(ScriptRuntime&);

    void destroyWorker(WorkerLoad* worker);

    struct CompiledModule {
        Vector<char> name;
        Vector<char> base;
        js::Global code;
    };

    struct ModulePreparation {
        ScriptDocument* owner { nullptr };
        Vector<char> name;
        Ref<PreparedScript> script;
        js::Global callback;
    };

    friend class Request;
    static js::Value proxyCall(js::Context*, js::Value, int, js::Value*, int);
    js::Value windowProxy(u32, bool foreign = false);
    js::Value keptWindow(u32 id, bool foreign);
    js::Context* newWindowContext();

    static js::Value postMiniAppEvent(js::Context*, js::Value, int, js::Value*);
    static js::Value nativeCall(js::Context* context, js::Value self, int count, js::Value* arguments, int magic);
    static js::Value readNodeProperty(js::Context* context, js::Value self, int operation);
    static js::Value createNodeAccessors(js::Context* context);
    static u32 resolveFormState(void* context, dom::Element* element);
    static dom::Element* parserElement(void*, dom::Element*, StringView, bool, lxb_html_token_t*);
    js::Value call(int operation, int count, js::Value* arguments);
    void runInsertedElements();
    static ScriptDocument* elementOwner(js::Context*, js::Value object, dom::Element*& element);
    static int findFormProperty(js::Context*, js::Value object, js::Key key, js::Property*);
    static int listFormProperties(js::Context*, js::Value object, Vector<js::PropertyName>& names);
    static int reservesFormProperty(js::Context*, js::Value object, js::Key key);
    static int findOption(js::Context*, js::Value object, js::Key key, js::Property*);
    static int listOptions(js::Context*, js::Value object, Vector<js::PropertyName>& names);
    static int reservesOption(js::Context*, js::Value object, js::Key key);
    static int assignOption(js::Context*, js::Value object, js::Key key, js::Value value);
    const Vector<dom::Element*, Pool::Script>& formControls(dom::Element* form);
    js::Value checkInsertion(dom::Node* parent, dom::Node* node, dom::Node* reference, bool replacing);
    const double* canvasCommands(js::Value* arguments, CanvasPath*& path, usize& used);
    const double* appendCanvasPath(js::Value* arguments, CanvasPath*& path);
    CanvasQueue* canvasQueue(js::Value object);
    js::Value canvasShape(int count, js::Value* arguments);
    js::Value paintCanvasPath(int count, js::Value* arguments);
    js::Value paintCanvasBitmap(int operation, int count, js::Value* arguments);
    js::Value executeCanvas(int count, js::Value* arguments);
    js::Value presentCanvas(dom::Node* node, int count, js::Value* arguments);
    static const webgl::Host kGraphicsHost;
    static js::ClassId graphicsClass(js::Context* context);
    static image::Image* graphicsSource(js::Context* context, js::Value element);
    static Ref<image::Image> graphicsPixels(js::Context* context, const image::Image& picture, u32 width, u32 height);
    static bool presentGraphics(js::Context* context, js::Value canvas, Ref<image::Image>&& frame);
    js::Value resampleCanvas(int count, js::Value* arguments);
    MH_ALWAYS_INLINE js::Value wrap(dom::Node* node)
    {
        if (!node)
            return js::kNull;
        const Wrapper* existing = wrapperFor(node);
        return existing ? static_cast<js::Value>(existing->object) : createWrapper(node, js::kUndefined);
    }
    js::Value createWrapper(dom::Node* node, js::Value given);
    dom::Node* ownerDocument(dom::Node* node);
    void assignDocument(dom::Node* node, dom::Node* owner, bool parsed = false);
    void forgetStreamed(dom::Node* document);
    struct ParserPosition {
        dom::Node* parent;
        dom::Node* last;
        dom::Node* beforeLast;
        usize textLength;
        Vector<char> text;
    };
    void collectMovedPositions(lxb_html_document_t* inert, Vector<ParserPosition, Pool::Script>& positions) const;
    js::Value announceParsed(dom::Node* document, Vector<ParserPosition, Pool::Script>& positions);
    lxb_html_document_t* newInertDocument();
    lxb_html_document_t* inertDocumentFor(dom::Node* node);
    ScriptDocument* entryDocument();
    lxb_html_parser_t* inertParser();
    struct ClonedNode {
        dom::Node* source;
        dom::Node* target;
    };
    dom::Node* cloneTree(dom::Node* node, dom::Node* owner, bool deep, ScriptDocument* former = nullptr, Vector<ClonedNode, Pool::Script>* clones = nullptr);
    Wrapper* foreignWrapper(js::Value value) const;
    js::Value transferNode(dom::Node* owner, Wrapper* source);
    dom::Node* unwrap(js::Value value) const;
    js::Value string(StringView text);
    void attributeChanged(dom::Element* element, StringView name, bool noNamespace);
    bool text(js::Value value, Vector<char>& output);
    bool plainProperty(js::Value object, const char* name, js::Value& output);
    void describe(js::Value value, Vector<char>& output);
    static void queueMediaElementsCallback(void* opaque);
    static void noteParsedDetails(void* opaque, dom::Element* element);
    js::Value parsedDetails(js::Value callback);
    enum class QueryMode : u8 { First, All, Matches, Closest, Collection };
    const SelectorQuery* parsedSelector(StringView selector);
    enum class Member : int;
    enum MutationFlag : u32 {
        kObserversPresent = 1,
        kRangesLive = 2,
        kDialogsOpen = 4,
        kStylesPending = 8,
        kCustomElementsDefined = 16,
        kBuiltInElementsExtended = 32,
        kIteratorsLive = 64,
        kDetailsGrouped = 128,
        kFormReferrersPresent = 256,
        kChildListsObserved = 512,
        kSubtreesObserved = 1024,
        kInsertionsWatched = 2048,
        kStyleAttributeObserved = 4096,
        kReactionsDeferred = 8192,
        kFormAssociatedDefined = 16384,
        kMutationObserved = kObserversPresent | kRangesLive | kDialogsOpen | kStylesPending | kIteratorsLive | kDetailsGrouped | kFormReferrersPresent
            | kInsertionsWatched,
    };
    static js::Value callMember(js::Context* context, js::Value self, int count, js::Value* arguments, int member);
    static js::Value readMember(js::Context* context, js::Value self, int member);
    static js::Value writeMember(js::Context* context, js::Value self, js::Value value, int member);
    js::Value createMember(js::Value name, js::Value fallback);
    js::Value performMember(Member member, js::Value self, int count, js::Value* arguments, bool& handled);
    js::Value createNamespacedElement(StringView name, StringView nameSpace, StringView prefix, dom::Node* owner);
    js::Value insertChild(dom::Node* parent, dom::Node* child, dom::Node* reference, bool followUpDeferred);
    void removeChild(dom::Node*);
    js::Value insertPlainly(dom::Node* parent, js::Value child, dom::Node* reference, bool& handled);
    js::Value writeTextPlainly(dom::Node* node, js::Value self, js::Value value, bool nullIsEmpty, bool& handled);
    js::Value editTokens(dom::Element* element, int count, js::Value* arguments);
    js::Value attributeText(const lxb_dom_attr_t* attribute);
    js::Value writePlainValue(dom::Element* element, StringView name, js::Value value);
    js::Value writePlainText(dom::Element* element, StringView name, StringView data);
    js::Value styleOperation(int operation, dom::Element* element, int count, js::Value* arguments);
    bool writesStylePlainly(dom::Element* element) const;
    void noteSerializedStyle(dom::Node* node, bool serialized);
    bool observesAttribute(u32 reactions, StringView name) const;
    js::Value defineReactions(int count, js::Value* arguments);
    js::Value editToken(dom::Element* element, int count, js::Value* arguments);
    js::Value writeCustomElementValue(js::Value self, dom::Element* element, const lxb_dom_attr_t* attribute, StringView name, js::Value value);
    bool writesPlainAttributes() const { return !(m_mutationFlags & (kObserversPresent | kBuiltInElementsExtended | kFormReferrersPresent)); }
    bool needsReactions(dom::Node* parent, dom::Node* target, bool childrenOnly, bool customElements, bool builtInElements);
    bool changesSlots(dom::Node* parent, dom::Node* target, bool childrenOnly);
    Wrapper* soleReactingElement(dom::Node* parent, dom::Node* target);
    js::Value runReaction(js::Value callback, js::Value self, int count, js::Value* arguments);
    js::Value insertReacting(dom::Node* parent, dom::Node* child, dom::Node* reference, bool& handled);
    js::Value removeReacting(dom::Node* node, bool& handled);
    bool mutatesPlainly(dom::Node* parent, dom::Node* target, bool childrenOnly);
    js::Value eventPath(dom::Node* target, bool composed, bool reachesWindow);
    js::Value eventTargets(dom::Node* target, js::Value path);
    bool findClickSubject(dom::Node* target, bool bubbles, dom::Node*& subject);
    u32 clickTraits(dom::Node* target, bool togglesCheckbox);
    js::Value nextListener(int count, js::Value* arguments);
    js::Value eventRoute(int count, js::Value* arguments);
    Vector<char>& eventHandlerName(u32 typeNumber, Vector<char>& unnumbered);
    js::Value adoptStyleSheets(int count, js::Value* arguments);
    struct AdoptedSource {
        u32 id;
        Vector<char> text;
    };
    Vector<u32, Pool::Script> m_adoptedIds;
    Vector<dom::Node*, Pool::Script> m_adoptedScopes;
    Vector<AdoptedSource, Pool::Script> m_adoptedSources;
    bool m_adoptedSheetsChanged { false };
    u32 m_windowListenerTypes { 0 };
    Vector<Vector<char>> m_eventHandlerNames;
    static constexpr usize kNotificationCount = 11;
    static const char* const kNotifications[kNotificationCount];
    u32 m_notificationListeners[kNotificationCount] {};
    static u32 notificationIndex(StringView type);
    static bool listensForEvent(dom::Node*, u32 listenerTypes, u32 types, StringView handler);
    bool notificationIsHeard(dom::Node* target, const char* type, bool bubbles) const;
    js::Value wrapAll(const Vector<dom::Node*, Pool::Script>& nodes);
    bool collectCustomElements(dom::Node* root, bool childrenOnly, bool builtIns, Vector<dom::Node*, Pool::Script>* found);
    bool hasCustomElements(dom::Node* root, bool childrenOnly, bool builtIns);
    js::Value query(dom::Node* root, js::Value selector, QueryMode mode, js::Value prototype = js::kUndefined);
    js::Value setTimer(js::Value callback, u32 delay, bool repeat, bool throttled, bool frame = false);
    void startTimer(Timer& timer, u32 delay);
    void scheduleDeferredTick();
    void releaseDeferredTimers(u64 limit);
    static void deferredTimersDue(void* context);
    void clearTimer(u32 id);
    static void timerFired(void* context);
    void fireTimer(Timer& timer);
    void destroyRequest(Request* request);
    js::Value startRequest(int count, js::Value* arguments);
    void loadRequest(Request& request, const net::Url& url, net::LoadOptions& options, int count, js::Value* arguments);
    js::Value statusText(const net::ResourceLoader& loader);
    bool requestResponse(Request& request, js::Value (&values)[6], net::NetError error);
    void requestFinished(Request& request, net::NetError error);
    static ScriptSource classicSource(StringView source, StringView url);
    void evaluate(const ScriptSource& source, const PreparedScript* prepared, StringView url, dom::Element* script, Vector<char>* markup = nullptr);
    void identifyScript(ScriptSource& source, bool cacheable);
    Ref<PreparedScript> prepareScript(ScriptSource&& source, bool cacheable);
    js::Value readPreparedScript(const PreparedScript& script);
#if defined(__APPLE__)
    void storeCachedScript(const ScriptSource& source, const u8 (&tag)[32], const u8* bytes, usize size);
    js::Value readCachedScript(const ScriptSource& source);
#endif
    js::Value compileScript(const ScriptSource& source, const PreparedScript* prepared);
    ModulePreparation* modulePreparation(StringView name);
    void destroyModulePreparation(ModulePreparation* preparation);
    static void modulePrepared(void* context);
    void report(const char* origin, bool notifyPage = true);
    void mutated(dom::Node* node, Mutation mutation);
    bool isConnected(dom::Node* node);
    bool callDispatcher(js::Value target, const char* type, bool bubbles, bool cancelable,
        StringView animationName = {}, double seconds = 0, StringView pseudo = {}, u32 animation = 0, u32 animationEventKind = 0, double animationTimelineTime = 0);
    static char* normalizeModule(js::Context* context, const char* base, const char* name, js::Value attributes);
    static js::Value loadModule(js::Context*, const char* name);
    static void prepareMeta(js::Context*, const char* name, js::Value meta);
    static js::Value importModule(js::Context*, const char* base, const char* name, js::Value attributes);
    static js::Value resolveImportMeta(js::Context*, js::Value, int, js::Value*, int, js::Value*);

    js::Value createDeviceLibrary(js::Value platform);
    void deviceActivityChanged();
    device::Access deviceAccess() override { return m_host->scriptDeviceAccess(); }
    net::EventLoop& deviceLoop() override;
    device::FeatureMask deviceFeatures() const override;
    void deviceOrigin(Vector<char>& output) const override;
    StringView deviceAddress() const override;
    bool deviceActive() const override;
    bool deviceIsPrivate() const override { return m_host->scriptPrivateProfile() != nullptr; }
    bool deviceFocused() const override { return m_host->scriptDeviceFocused(); }
    double deviceTime(u64 microseconds) const override { return (static_cast<double>(microseconds) - static_cast<double>(m_timeOrigin)) / 1000.0; }
    void deviceActivated() override { m_host->scriptNotifyUserActivation(); }
    void deviceCall(js::Value function, int count, js::Value* arguments) override;

    ScriptRuntime& m_runtime;
    ScriptHost* m_host;
    u64 m_timeOrigin;
    double m_epochTimeOrigin;
    js::Context* m_context { nullptr };
    IndexedDBAccess m_indexedDB;
    js::Global m_storageReceiver;
    WebStorageArea* m_localStorage { nullptr };
    Vector<char, Pool::Network> m_localStorageOrigin;
    struct Rejection {
        js::Global promise;
        js::Global reason;
        bool handled;
    };
    static void reportRejections(void*);
    Vector<Rejection, Pool::Script> m_rejections;
    net::TimerId m_rejectionTimer;
    net::TimerId m_releaseTimer;
    usize m_memoryAfterRelease { 0 };
    u64 m_lastRelease { 0 };
    bool m_detachedLately { false };
    bool m_releaseFollowsCollection { false };
    bool m_releaseIsUrgent { false };
    bool m_releasingNodes { false };
    js::Global m_rejectionHandler;
    js::Global m_errorReporter;
    Vector<char> m_markup;
    js::Global m_dispatcher;
    js::Global m_performanceRecord;
    js::Global m_prototypeFor;
    js::Global m_setCurrentScript;
    js::Global m_formState;
    js::Global m_touchDispatcher;
    js::Global m_realm;
    js::Global m_customElement;
    js::Global m_hrefValue;
    Vector<char, Pool::Script> m_hrefText;
    js::Global m_customAttributeChanged;
    js::Global m_namedControls;
    js::Global m_assignOption;
    dom::Element* m_listedForm { nullptr };
    u32 m_listedVersion { 0 };
    Vector<dom::Element*, Pool::Script> m_formControls;
    Vector<dom::Element*, Pool::Script> m_formImages;
    js::Global m_mediaElementsCallback;
    js::Global m_parsedDetailsCallback;
    Vector<js::Global, Pool::Script> m_parsedDetails;
    u32 m_dynamicMarkupDepth { 0 };
    bool m_resolvingFormState { false };
    bool m_discarded { false };
    device::Binding* m_devices { nullptr };
    bool m_deferredFormState { false };
    js::Global m_geometryChanged;
    js::Global m_fontFacesChanged;
    js::Global m_parserMoved;
    js::Global m_documentBinding;
    js::Global m_controlAction;
    js::Global m_moduleControl;
    js::Global m_moduleResolve;
    js::Global m_moduleImport;
    bool sharesOriginWithAllWindows() const;
    void describeOrigin(Vector<char, Pool::Network>& origin) const;
    bool sharesOrigin(const ScriptDocument& other) const;
    js::Value windowView(u32 id);
    u32 m_frameId { 0 };
    js::Global m_frameProxy;
    js::Global m_frameBinding;
    js::Global m_window;
    js::Global m_prepareWindowMessage;
    js::Global m_receiveWindowMessage;
    js::Global m_windowMessageException;
    js::Global m_departPorts;
    js::Global m_receiveLock;
    js::Global m_receivePortPacket;
    u32 m_serial { 0 };
    js::Global m_errorStackGetter;

    Vector<CompiledModule, Pool::Script> m_modules;
    Vector<ModulePreparation*, Pool::Script> m_modulePreparations;
    HashMap<StringView, usize, DefaultHash<StringView>, Pool::Script> m_moduleIndices;
    Wrapper* m_firstWrapper { nullptr };
    Wrapper* m_spareWrappers { nullptr };
    usize m_youngWrappers { 0 };
    Arena m_wrapperMemory { Pool::Script };
    static constexpr usize kNodeTypes = 16;
    js::ObjectKind m_typeKinds[kNodeTypes];
    Vector<js::ObjectKind, Pool::Script> m_htmlKinds;
    bool m_windowBlocksTouch { false };
    HashMap<dom::Node*, dom::Node*, DefaultHash<dom::Node*>, Pool::Script> m_nodeDocuments;
    HashMap<dom::Node*, uintptr_t, DefaultHash<dom::Node*>, Pool::Script> m_attachedAttributeNames;
    usize m_reportedNodeMemory { 0 };
    u32 m_detachments { 0 };
    u32 m_createdDocuments { 0 };
    lxb_html_parser_t* m_inertParser { nullptr };
    Vector<js::Global, Pool::Script> m_memberFallbacks;
    u32 m_mutationFlags { 0 };
    Vector<Timer*, Pool::Script> m_timers;
    Vector<Request*, Pool::Script> m_requests;
    Vector<WorkerLoad*, Pool::Script> m_workers;
    u32 m_nextWorker { 1 };
    u32 m_nextTimer { 1 };
    net::TimerId m_deferredTick;
    u64 m_deferredTickTime { 0 };
    SelectorCache m_selectors;
    u32 m_nextRequest { 1 };
    u32 m_releaseCollections { 0 };
    HashMap<dom::Node*, bool, DefaultHash<dom::Node*>, Pool::Script> m_inertDocuments;
    Vector<dom::Node*, Pool::Script> m_streamedDocuments;
    bool m_keepsFormerNodes { false };
    js::Global m_reactionFailed;
    struct ElementReactions {
        Vector<Vector<char>, Pool::Script> observed;
        js::Global attributeChanged;
        js::Global connected;
        js::Global disconnected;
    };
    Vector<ElementReactions, Pool::Script> m_elementReactions;
    js::ObjectKind m_dashedKind;
    js::ObjectKind m_shadowKind;
    dom::IdentifiedElements m_identifiedElements;
    void leaveWindow();
    js::Global m_windowActivity;
};

}
