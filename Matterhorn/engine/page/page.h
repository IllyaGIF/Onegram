#pragma once

#include "page/content.h"

namespace mh::page {

class Page;

class PageClient {
public:
    virtual void pageFocus(Page&) = 0;
    virtual void pageNavigationStarted(const net::Url& url) = 0;
    virtual void pageContentChanged() = 0;
    virtual void pageNavigationFinished(net::NetError error) = 0;
    virtual void pageScrollRequested(float x, float y) = 0;
    virtual void pageZoomRequested(const TouchZoom&) = 0;
    virtual bool pagePanStarted(const PanGesture&) { return false; }
    virtual void pagePanMoved(u64, float, float) {}
    virtual void pageOpenExternal(const net::Url& url) = 0;
    virtual bool pageDialog(script::DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result) = 0;
    virtual void pageTextInput(TextInputState&& state) = 0;
    virtual void pageMiniAppEvent(u32, StringView, StringView) {}

protected:
    ~PageClient() = default;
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
    void finishPan();
    void startPan(u32 documentId, u32 identifier, u64 scroller, bool horizontal);
    Ref<TouchMap> touchMap(u32 documentId);
    void scrollPannedElement(u64 scroller, float x, float y);
    void resumeAnimations();
    void setAnchorsDetached(u32 documentId, bool detached);
    void setVisible(bool visible);
    bool flush();
    void dialogKey(StringView key);
    void editTextInput(u32 documentId, u32 session, u32 revision, StringView value, u32 start, u32 end, bool finish, bool submit);

    bool isLoading() const { return m_loading; }
    const net::Url& provisionalUrl() const { return m_pendingUrl; }
    const Content* content() const { return m_current; }
    u32 generation() const { return m_generation; }
    void purgeSvgCache();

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
        Traverse,
        Close,
    };

    struct HistoryEntry {
        net::Url url;
        u32 documentId;
    };

    Page* windowPage(u32 id) const;
    Content* contentWindow(u32 id) const override;
    u32 contentAllocateContext() override;
    u32 contentContextId() const override { return m_contextId; }
    u32 contentWindowGroup() const override { return m_group; }
    bool contentOpenWindow(Content&, StringView, const net::Url*, u32&, bool, bool, StringView) override;
    u32 contentNamedWindow(StringView) const override;
    bool contentWindowClosed(u32) const override;
    u32 contentOpener(u32, bool) override;
    void contentWindowAction(u32, u32) override;
    StringView contentWindowName(const StringView*) override;
    bool closeWindow();
    Page* m_owner { this };
    u32 m_group { 0 };
    Vector<Page*> m_windows;
    Vector<char> m_name;
    u32 m_contextId { 0 };
    u32 m_nextContextId { 1 };
    u32 m_focusedContext { 0 };
    u32 m_opener { ~0u };
    u16 m_popupSandbox { 0 };
    bool m_closed { false };
    bool m_closing { false };
    bool m_scriptOpened { false };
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
    void contentMiniAppEvent(const Content&, StringView, StringView) override;
    bool contentBroadcastActive(const Content& content) const override { return !m_closed && (m_pendingEntered ? m_pending == &content : m_current == &content); }
    void contentInvalidated(Content& content) override;
    void contentNavigate(Content& content, NavigationRequest&& request) override;
    void contentCancelNavigation(Content&) override;
    usize contentHistoryLength(const Content&) const override;
    void contentReload(Content& content) override;
    void contentTraverse(Content& content, i32 delta) override;
    void contentPushState(Content& content, const net::Url& url, bool replace) override;
    void contentScroll(Content& content, float x, float y) override;
    void contentZoom(Content& content, const TouchZoom& zoom) override;
    bool contentPan(Content& content, const PanGesture& gesture) override;
    void contentPanMoved(Content& content, u64 scroller, float x, float y) override;
    bool contentDialog(Content& content, script::DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result) override;
    void contentTextInput(Content& content, TextInputState&& state) override;

    bool startNavigation(const net::Url& url, NavigationKind kind, usize historyIndex, bool userActivated, bool typed, NavigationRequest* request = nullptr);
    bool navigateWithinDocument(const net::Url& url, NavigationKind kind, usize historyIndex, bool replace);
    bool traverse(usize index);
    void scheduleScriptAction(ScriptAction action);
    static void scriptActionFired(void* self);
    void commit();
    void loadGenerated(const net::Url& url, StringView title, StringView message);
    Content* createContent(const net::Url& url);
    void discardPending(bool restoreVisibility = true);
    void recordHistory(const net::Url& url, u32 documentId, bool replace);
    bool scrollToFragment(const Content& content, StringView fragment);

    net::NetworkContext& m_network;
    text::FontContext& m_fonts;
    PageClient& m_client;
    script::ScriptRuntime* m_runtime;
    const bool m_compositeFixed;
    net::ResourceLoader m_loader;
    Content* m_current { nullptr };
    Content* m_pending { nullptr };
    bool m_visible { true };
    bool m_pendingEntered { false };
    bool m_pendingImage { false };
    Vector<HistoryEntry> m_history;
    usize m_historyIndex { 0 };
    usize m_pendingHistoryIndex { 0 };
    net::Url m_miniAppOrigin;
    net::Url m_pendingUrl;
    net::NavigationTiming m_navigationTiming;
    Vector<u8> m_pendingBody;
    net::HeaderList m_pendingHeaders;
    NavigationRequest m_scriptRequest;
    net::TimerId m_scriptTimer;
    ScriptAction m_scriptAction { ScriptAction::None };
    i32 m_scriptDelta { 0 };
    u32 m_nextDocumentId { 1 };
    u32 m_traceNavigation { 0 };
    Screen m_screen;
    net::NetError m_pendingError { net::NetError::None };
    u32 m_generation { 0 };
    NavigationKind m_pendingKind { NavigationKind::Normal };
    bool m_loading { false };
    bool m_httpsUpgradeFallback { false };
    bool m_pendingReplace { false };
};

}
