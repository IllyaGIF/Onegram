#pragma once

#include "page/article.h"
#include "page/content.h"

namespace mh::page {

class Page;

struct PageTarget {
    net::Url link;
    Vector<char> linkText;
    net::Url image;
};

struct HistoryEntry {
    net::Url url;
    Vector<char> title;
    Vector<u8> state;
    u32 document { 0 };
    float scrollX { 0 };
    float scrollY { 0 };
    bool manualScrollRestoration { false };
};

class PageClient {
public:
    virtual PageClient* pageOpening(Page&, bool, bool) { return this; }
    virtual void pageClosed(Page&) {}
    virtual void pageFocus(Page&) = 0;
    virtual void pageNavigationStarted(const net::Url& url) = 0;
    virtual void pageContentChanged() = 0;
    virtual void pageNavigationFinished(net::NetError error) = 0;
    virtual void pageScrollRequested(float x, float y) = 0;
    virtual void pageZoomRequested(const TouchZoom&) = 0;
    virtual bool pagePanStarted(const PanGesture&) { return false; }
    virtual void pagePanMoved(u64, float, float) {}
    virtual bool pageDownloadRequested(Page&, DownloadRequest&&) { return false; }
    virtual void pageOpenExternal(const net::Url& url) = 0;
    virtual device::Access pageDeviceAccess() { return {}; }
    virtual bool pageWantsDesktop(const net::Url&) const { return false; }
    virtual bool pageDialog(script::DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result) = 0;
    virtual void pageTextInput(TextInputState&& state) = 0;
    virtual void pageChoices(ChoiceList&&) {}
    virtual void pageChooseFiles(FileRequest&&) {}
    virtual bool pageSupportsFullscreen() const { return false; }
    virtual void pageMediaChanged(bool) { }
    virtual bool pageFullscreenRequested(bool) { return false; }
    virtual void pageMiniAppEvent(u32, StringView, StringView) {}

protected:
    ~PageClient() = default;
};

struct FindResult {
    u32 count { 0 };
    u32 index { 0 };
    PlaneRect rect {};
};

class Page final : private net::ResourceClient, private ContentClient {
public:
    Page(net::NetworkContext& network, text::FontContext& fonts, PageClient& client, script::ScriptRuntime* runtime, bool compositeFixed = false);
    ~Page();

    Page(const Page&) = delete;
    Page& operator=(const Page&) = delete;

    void setScreen(const Screen& screen);
    const Screen& screen() const { return m_screen; }

    bool loadInput(StringView input);
    void launchMiniApp(StringView url);
    void sendMiniAppEvent(u32 documentId, StringView name, StringView json);
    bool navigate(const net::Url& url, bool userActivated);
    void stop();
    void reset();
    void reload();
    bool canGoBack() const { return m_historyIndex > 0; }
    bool canGoForward() const { return m_historyIndex + 1 < m_history.size(); }
    bool goBack();
    bool goForward();
    bool activate(float x, float y);
    void touch(TouchPhase phase, const TouchInput* contacts, usize count, u32 documentId);
    void setScrollPosition(float x, float y);
    void setVisualViewport(float scale, float width, float height);
    void finishPan();
    void startPan(u32 documentId, u32 identifier, u64 scroller, bool horizontal);
    Ref<TouchMap> touchMap(u32 documentId);
    void scrollPannedElement(u64 scroller, float x, float y);
    void resumeAnimations();
    void repaintLiveCanvases();
    void setAnchorsDetached(u32 documentId, bool detached);
    FindResult findText(StringView text, bool forward);
    void resetFind();
    bool selectedText(Vector<char>& text);
    bool selectTextAt(float x, float y);
    void clearSelection();
    void setPrivateStorage(const Ref<script::PrivateStorage>& storage);
    bool isDesktopMode() const { return m_desktopMode; }
    void setVisible(bool visible);
    void setFrozen(bool frozen);
    bool isFrozen() const { return m_frozen; }
    void copyHistory(Vector<HistoryEntry>& entries, usize& index);
    bool restoreHistory(const Vector<HistoryEntry>& entries, usize index);
    bool targetAt(float x, float y, PageTarget& target);
    bool hasArticle();
    bool showReader(const ReaderStyle& style);
    void hideReader();
    bool showsReader() const { return m_covered; }
    void keepWindows() { m_keepsWindows = true; }
    static void destroyWindow(Page& window);
    bool flush();
    void dialogKey(StringView key);
    void finishChoices(u32 documentId, u32 frame, u32 session, bool accepted, StringView chosen);
    void finishFiles(u32 documentId, u32 frame, u32 session, const Vector<ChosenFile>& files);
    void editTextInput(u32 documentId, const TextInputEdit& edit, StringView text);

    u32 session() const { return m_session; }
    bool isLoading() const { return m_loading; }
    const net::Url& provisionalUrl() const { return m_pendingUrl; }
    const Content* content() const { return m_current; }
    u32 generation() const { return m_generation; }
    void purgeSvgCache();
    void restPausedMedia();
    void releaseForMemory(const char* reason);

    static constexpr usize kMaximumHistory = 100;

private:
    enum class NavigationKind : u8 {
        Normal,
        Reload,
        History,
    };

    enum class ScriptAction : u8 {
        None,
        Navigate,
        Reload,
        Close,
        ReleaseMemory,
    };

    struct HistoryStep {
        Ref<HistoryRecord> page;
        Vector<Ref<HistoryRecord>> frames;
    };

    struct WindowSet {
        WindowSet();
        static void destroy(WindowSet* set);

        AtomicRefCount refCount { 1 };
        const u32 id;
        Vector<Page*> pages;
        css::SharedSheetStore sheets;
        u32 focusedContext { 0 };
    };

    Page(Page& opener, PageClient& client);
    Page* windowPage(u32 id) const;
    static void memoryExhausted(void* self, u32 session);
    Content* contentWindow(u32 id) const override;
    u32 contentAllocateContext() override;
    u32 contentContextId() const override { return m_contextId; }
    const char* contentPrivateProfile() const override { return m_privateStorage ? m_privateStorage->profile() : nullptr; }
    u32 contentSession() const override { return m_session; }
    net::LoadGroup* contentLoadGroup() override { return &m_loads; }
    u64 contentWindowGroup() const override { return static_cast<u64>(m_windows->id) << 32 | m_group; }
    bool contentOpenWindow(Content&, StringView, NavigationRequest*, u32&, bool, bool) override;
    bool contentIsPopup() const override { return m_popup; }
    u32 contentNamedWindow(StringView) const override;
    bool contentWindowClosed(u32) const override;
    u32 contentOpener(u32, bool) override;
    void contentWindowAction(u32, u32) override;
    StringView contentWindowName(const StringView*) override;
    bool closeWindow();
    u32 m_group { 0 };
    Ref<WindowSet> m_windows;
    u32 m_session { 0 };
    Vector<char> m_name;
    u32 m_contextId { 0 };
    u32 m_opener { ~0u };
    bool m_popup { false };
    u16 m_popupSandbox { 0 };
    bool m_closed { false };
    bool m_closing { false };
    bool m_scriptOpened { false };
    bool m_frozen { false };
    bool m_desktopMode { false };
    bool m_modeChanged { false };
    net::LoadGroup m_loads;
    Ref<script::PrivateStorage> m_privateStorage;
    Vector<u16, Pool::Layout> m_findText;
    u32 m_findDocument { 0 };
    net::TimerId m_connectionTimer;
    static void dropConnections(void* opaque);
    static constexpr u32 kFrozenConnectionLifetime = 30000;
    bool m_keepsWindows { false };
    void enforceOpenerPolicy(const net::Url&, const net::HeaderList&);
    void replaceBrowsingContext();
    net::OpenerPolicy m_navigationOpenerPolicy { net::OpenerPolicy::UnsafeNone };
    net::Url m_navigationOpenerOrigin;
    bool m_navigationOpenerOpaque { true };
    bool m_navigationInitialBlank { false };
    bool m_navigationGroupSwitch { false };
    void onResourceRedirect(const net::Url& target, u16 status) override;
    void onResourceResponse(const net::Url& url, u16 status, const net::HeaderList& headers) override;
    void onResourceData(const u8* data, usize length) override;
    void onResourceFinished(net::NetError error) override;
    void contentReady(Content& content) override;
    bool contentShowable(Content& content) override;
    void contentMiniAppEvent(const Content&, StringView, StringView) override;
    bool contentBroadcastActive(const Content& content) const override { return !m_closed && (m_pendingEntered ? m_pending == &content : m_current == &content); }
    void contentInvalidated(Content& content) override;
    void contentNavigate(Content& content, NavigationRequest&& request) override;
    void contentCancelNavigation(Content&) override;
    usize contentHistoryLength(const Content&) const override;
    void contentReload(Content& content) override;
    void contentTraverse(Content& content, i32 delta) override;
    void contentAddHistory(Content& content, const Ref<HistoryRecord>& record, bool replace) override;
    void contentAddFrameHistory(Content& root, const Ref<HistoryRecord>& record, const Ref<HistoryRecord>& previous, bool replace) override;
    void contentFrameRemoved(Content& root, u32 frameId) override;
    void contentHistoryChanged(Content& content) override;
    void contentReplaceDocument(Content& content, StringView markup) override;
    void contentLoadComplete(Content& content) override;
    void contentScroll(Content& content, float x, float y) override;
    void contentZoom(Content& content, const TouchZoom& zoom) override;
    bool contentPan(Content& content, const PanGesture& gesture) override;
    void contentPanMoved(Content& content, u64 scroller, float x, float y) override;
    bool contentDialog(Content& content, script::DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result) override;
    device::Access contentDeviceAccess() const override { return m_client.pageDeviceAccess(); }
    bool contentSupportsFullscreen() const override { return m_client.pageSupportsFullscreen(); }
    void contentMediaChanged(bool starts) override { m_client.pageMediaChanged(starts); }
    bool contentFullscreenRequested(bool enter) override { return m_client.pageFullscreenRequested(enter); }
    bool contentDownload(DownloadRequest&& download) override { return m_client.pageDownloadRequested(*this, move(download)); }
    void contentTextInput(Content& content, TextInputState&& state) override;
    void contentChoices(ChoiceList&& list) override;
    void contentChooseFiles(FileRequest&& request) override;

    bool startNavigation(const net::Url& url, NavigationKind kind, usize historyIndex, bool userActivated, bool typed, NavigationRequest* request = nullptr);
    void cancelPendingNavigation(const Content& content);
    void abandonNavigation(net::NetError error);
    bool chooseDesktopMode(const net::Url& url);
    bool traverse(usize index);
    void scheduleScriptAction(ScriptAction action);
    static void scriptActionFired(void* self);
    void commit();
    void finishCommitted();
    void releaseDocument();
    void loadGenerated(const net::Url& url, StringView title, StringView message);
    Content* createContent(const net::Url& url);
    void discardPending(bool restoreVisibility = true);
    void addHistoryStep(const Ref<HistoryRecord>& record, const Ref<HistoryRecord>& previous, bool replace);
    void mergeHistorySteps();
    void adoptHistory(Content& content);
    static void traversalFired(void* self);
    Content* document() const { return m_covered ? m_covered : m_current; }
    void leaveReader();
    void restyleReader(const ReaderStyle& style);
    Content* activeContent() const { return m_pendingEntered && m_pending ? m_pending : m_current; }
    void enterPendingHistory();
    bool restoresScroll(const HistoryRecord& record) const;
    void saveScrollPosition();
    void restoreScrollPosition(bool loaded);

    net::NetworkContext& m_network;
    text::FontContext& m_fonts;
    PageClient& m_client;
    script::ScriptRuntime* m_runtime;
    const bool m_compositeFixed;
    net::ResourceLoader m_loader;
    Content* m_current { nullptr };
    Content* m_pending { nullptr };
    Content* m_covered { nullptr };
    ReaderStyle m_readerStyle;
    bool m_visible { true };
    bool m_pendingEntered { false };
    bool m_pendingImage { false };
    bool m_currentReceiving { false };
    Vector<HistoryStep> m_history;
    Vector<i32> m_traversals;
    net::TimerId m_traversalTimer;
    usize m_historyIndex { 0 };
    usize m_pendingHistoryIndex { 0 };
    net::Url m_miniAppOrigin;
    net::Url m_pendingUrl;
    net::Url m_pendingInitiator;
    net::Url m_pendingReferrer;
    net::ReferrerPolicy m_pendingReferrerPolicy { net::ReferrerPolicy::StrictOriginWhenCrossOrigin };
    Ref<DocumentSource> m_pendingSource;
    net::NavigationTiming m_navigationTiming;
    Vector<u8> m_pendingBody;
    net::HeaderList m_pendingHeaders;
    NavigationRequest m_scriptRequest;
    net::TimerId m_scriptTimer;
    ScriptAction m_scriptAction { ScriptAction::None };
    u32 m_traceNavigation { 0 };
    Screen m_screen;
    net::NetError m_pendingError { net::NetError::None };
    u32 m_generation { 0 };
    NavigationKind m_pendingKind { NavigationKind::Normal };
    bool m_loading { false };
    bool m_httpsUpgradeFallback { false };
    bool m_pendingReplace { false };
    bool m_pendingRecorded { false };
    bool m_restoringScroll { false };
    struct ReleasedDocument {
        Ref<HistoryRecord> record;
        Vector<TypedField> fields;
        float scrollX { 0 };
        float scrollY { 0 };
    } m_released;
    float m_restoreX { 0 };
    float m_restoreY { 0 };
};

}
