#pragma once

#include "memory_guard.h"
#include "desktop_sites.h"
#include "device/device_hub.h"
#include "file_download.h"
#include "net/cookie_jar.h"
#include "net/hsts.h"
#include "net/http_cache.h"
#include "net/network_thread.h"
#include "net/resolver.h"
#include "net/tls.h"
#include "page/page.h"
#include "paint/compositor.h"
#include "paint/rasterizer.h"
#include "platform/cpu_sampler.h"
#include "platform/thread.h"
#include "script/private_storage.h"
#include "script/script_runtime.h"
#include "text/glyph_cache.h"

namespace mh::app {

struct PlaneDamage {
    u32 plane { 0 };
    paint::PaintDamage damage;
};

struct PageState {
    Vector<char> url;
    Vector<char> title;
    u32 generation;
    u32 documentId;
    u32 traceNavigation;
    float contentWidth;
    float contentHeight;
    float layoutWidth;
    float initialScale;
    float minimumScale;
    float maximumScale;
    u32 canvasColor;
    bool hasContent;
    paint::Rect fixedBounds {};
    u32 damageBase { 0 };
    u32 finishedPan { 0 };
    paint::PaintDamage documentDamage;
    paint::PaintDamage fixedDamage;
    Ref<paint::Scene> scene;
    Ref<page::TouchMap> touchMap;
    Vector<PlaneDamage> planeDamage;
    bool loading;
    bool showsReader { false };
    bool canGoBack;
    bool canGoForward;
    u32 tab { 0 };
    float scrollX { 0 };
    float scrollY { 0 };
    net::NetError error { net::NetError::None };

    const paint::PaintDamage* damageFor(u32 plane) const;
};

struct TileImage {
    u32 generation;
    float scale;
    i32 column;
    i32 row;
    i32 size;
    u32* pixels;
    bool fixed { false };
    u32 documentId { 0 };
    u32 plane { 0 };
    paint::PixelRect area {};

    u32 planeId() const { return fixed ? paint::kFixedPlane : plane; }
    i32 width() const { return area.x1 - area.x0; }
    i32 height() const { return area.y1 - area.y0; }
};

struct TileCoordinate {
    i32 column;
    i32 row;
    bool fixed { false };
    u32 plane { 0 };

    u32 planeId() const { return fixed ? paint::kFixedPlane : plane; }
    bool operator==(const TileCoordinate&) const = default;
};

struct TileViewport {
    i32 firstColumn { 0 };
    i32 firstRow { 0 };
    i32 lastColumn { -1 };
    i32 lastRow { -1 };

    bool contains(TileCoordinate tile) const
    {
        return tile.column >= firstColumn && tile.column <= lastColumn && tile.row >= firstRow && tile.row <= lastRow;
    }

    bool operator==(const TileViewport&) const = default;
};

enum class MessageType : u8 {
    State,
    Scroll,
    Pan,
    PanMoved,
    Zoom,
    Tile,
    External,
    Dialog,
    TextInput,
    Choices,
    Files,
    MiniAppEvent,
    TabOpened,
    TabActivated,
    TabUpdated,
    TabClosed,
    Target,
    Image,
    Icon,
    Download,
    DownloadRequested,
    Found,
    Device,
    Fullscreen,
    Article,
    MemoryLow,
};

struct HostMessage {
    MessageType type;
    PageState state;
    TileImage tile;
    u32 scrollDocumentId;
    u32 scrollRequest { 0 };
    float x;
    float y;
    page::TouchZoom zoom;
    u32 zoomDocumentId;
    script::DialogKind dialog;
    Vector<char> text;
    Vector<char> defaultText;
    page::TextInputState textInput;
    page::ChoiceList choices;
    page::FileRequest fileRequest;
    u32 miniAppDocumentId { 0 };
    Vector<char> miniAppEventName;
    Vector<char> miniAppEventData;
    page::PanGesture pan;
    u32 panDocumentId { 0 };
    bool fullscreen { false };
    u32 tab { 0 };
    u32 openerTab { 0 };
    u32 activation { 0 };
    bool loading { false };
    net::NetError error { net::NetError::None };
    Vector<page::HistoryEntry> history;
    usize historyIndex { 0 };
    page::PageTarget target;
    u32 targetRequest { 0 };
    Vector<u8> image;
    DownloadState download;
    bool repeatable { false };
    page::FindResult found;
    u32 findRequest { 0 };
    bool hasArticle { false };
    u32 articleRequest { 0 };
    device::Request device;
};

class HostListener {
public:
    virtual void hostHasMessages() = 0;
    virtual void hostWantsRefresh() {}

protected:
    ~HostListener() = default;
};

class EngineHost final : private DownloadListener, private device::Platform, private MemoryGuardClient {
public:
    explicit EngineHost(HostListener& listener, bool compositeFixed = false, bool compositeLayers = false);
    ~EngineHost();

    EngineHost(const EngineHost&) = delete;
    EngineHost& operator=(const EngineHost&) = delete;

    void setRequestFilter(net::RequestFilter* filter);
    void setOffersDownloads(bool offers);
    void setSupportsFullscreen(bool supports);
    bool start(const char* dataDirectory, const char* cacheDirectory, StringView userAgent, StringView acceptLanguage, const page::Screen& screen);
    void shutdown();

    void loadInput(StringView input, u32 tab = 0);
    void launchMiniApp(StringView url);
    void sendMiniAppEvent(u32 documentId, StringView name, StringView json);
    void goBack();
    void goForward();
    void reload();
    void stopLoading();
    void resetPage();
    void setScreen(const page::Screen& screen);
    void setVisible(bool visible);
    void suspend();
    void resume();
    void tap(float x, float y, u32 documentId = 0);
    void touch(page::TouchPhase phase, const page::TouchInput* contacts, usize count, u32 documentId);
    void dialogKey(StringView key, u32 documentId = 0);
    void acceptScroll(u32 request);
    void setScrollPosition(float x, float y, u32 documentId = 0, u64 scroller = 0);
    void setVisualViewport(float scale, float width, float height, u32 documentId);
    u32 finishPan(u32 documentId);
    void startPan(u32 documentId, u32 identifier, u64 scroller, bool horizontal);
    void answerDialog(bool accepted, StringView text);
    void finishChoices(u32 documentId, u32 frame, u32 session, bool accepted, StringView chosen);
    void finishFiles(u32 documentId, u32 frame, u32 session, Vector<page::ChosenFile>&& files);
    void editTextInput(u32 documentId, page::TextInputEdit edit, StringView previous, StringView value);
    void requestTiles(u32 generation, float scale, i32 size, const TileCoordinate* tiles, u32 count, u32 documentId = 0, TileViewport visible = {});
    void purgeMemory();
    void systemWarnedAboutMemory() { m_memoryGuard.systemWarned(); }
    void persist();
    u32 openTab(bool isPrivate = false);
    void endPrivateBrowsing();
    DesktopSites& desktopSites() { return m_desktopSites; }
    u32 findText(StringView text, bool forward);
    void resetFind();
    u32 findArticle();
    void showReader(const page::ReaderStyle& style);
    void hideReader();
    void clearSelection();
    void restoreTab(u32 tab, Vector<page::HistoryEntry>&& history, usize index);
    u32 selectTab(u32 tab);
    u32 closeTab(u32 tab, u32 successor = 0);
    void clearSiteData();
    void reportDevice(device::Report&& report);
    void setPermission(StringView origin, device::FeatureMask features, device::PermissionState state);
    u32 requestTarget(float x, float y, u32 documentId);
    void fetchImage(StringView url);
    void fetchIcon(u32 tab);
    u32 startDownload(StringView url, StringView referrer, const char* path, u32 tab = 0);
    void acceptDownload(u32 id, const char* path);
    void cancelDownload(u32 id);
    bool synchronizeRefresh(u64 refreshMicroseconds, u32 periodMicroseconds) { return m_loop.synchronizeRefresh(refreshMicroseconds, periodMicroseconds); }

    void takeMessages(Vector<HostMessage>& output, bool acceptScene = true);
    static void releaseTile(TileImage& tile);
    static void releaseTilePixels(u32* pixels);

    static constexpr usize kThreadStackSize = script::ScriptRuntime::kThreadStackSize;
    static constexpr u32 kCookieSaveDelay = 5000;
    static constexpr usize kDiskCacheCapacity = 24 * 1024 * 1024;
    static constexpr usize kPrivateCacheCapacity = 4 * 1024 * 1024;
    static constexpr usize kImageCacheBudget = 16 * 1024 * 1024;
    static constexpr usize kRasterTileCapacity = 40;
    static constexpr u32 kFirstTab = 1;
    static constexpr u32 kFreezeDelay = 1000;

private:
    enum class CommandType : u8 {
        LoadInput,
        Back,
        Forward,
        Reload,
        Stop,
        Reset,
        Screen,
        Visibility,
        Suspend,
        Tap,
        Touch,
        Scroll,
        VisualViewport,
        FinishPan,
        StartPan,
        Purge,
        RestMedia,
        ReleasePage,
        Persist,
        Quit,
        TextInput,
        FinishChoices,
        FinishFiles,
        DialogKey,
        LaunchMiniApp,
        SendMiniAppEvent,
        OpenTab,
        RestoreTab,
        SelectTab,
        CloseTab,
        ClearSiteData,
        Target,
        FetchImage,
        FetchIcon,
        StartDownload,
        AcceptDownload,
        CancelDownload,
        EndPrivateBrowsing,
        Find,
        ResetFind,
        FindArticle,
        ShowReader,
        HideReader,
        Device,
        Permission,
        ClearSelection,
    };

    struct Command {
        EngineHost* host;
        CommandType type;
        page::Screen screen;
        float x;
        float y;
        float scale;
        Vector<char> text;
        Vector<page::TouchInput> contacts;
        Vector<char> miniAppEventName;
        page::TouchPhase touchPhase { page::TouchPhase::Cancel };
        u32 interruption { 0 };
        u32 documentId { 0 };
        u32 scrollRequest { 0 };
        u64 scroller { 0 };
        u32 contact { 0 };
        u32 pan { 0 };
        bool horizontal { false };
        u32 frame { 0 };
        u32 session { 0 };
        page::TextInputEdit edit;
        bool visible { true };
        bool submit { false };
        bool isPrivate { false };
        bool complete { true };
        bool forward { false };
        u32 findRequest { 0 };
        u32 articleRequest { 0 };
        page::ReaderStyle readerStyle;
        u32 tab { 0 };
        u32 successor { 0 };
        u32 activation { 0 };
        u32 targetRequest { 0 };
        u32 download { 0 };
        Vector<char> referrer;
        Vector<char> path;
        Vector<page::ChosenFile> files;
        Vector<page::HistoryEntry> history;
        usize historyIndex { 0 };
        device::Report device;
        device::FeatureMask features { 0 };
        device::PermissionState permission { device::PermissionState::Prompt };
    };

    struct PrivateSession {
        explicit PrivateSession(EngineHost& host);
        static void destroy(PrivateSession* session);

        AtomicRefCount refCount { 1 };
        net::CookieJar cookies;
        net::HstsStore hsts;
        net::HttpCache cache;
        net::NetworkContext network;
        Ref<script::PrivateStorage> storage;
        device::PermissionStore permissions;
    };

    struct DownloadOffer {
        u32 id { 0 };
        page::DownloadRequest request;
        Ref<PrivateSession> session;
        bool desktop { false };
    };

    struct TabScripts {
        u32 tab;
        u32 session;
    };

    class ImageFetch final : public net::ResourceClient {
    public:
        ImageFetch(EngineHost& host, const Ref<PrivateSession>& session)
            : m_host(host)
            , m_session(session)
            , m_loader(host.networkOf(session), *this)
        {
        }

        void start(StringView address, const net::Url* page);

    private:
        static constexpr usize kMaximumSize = 32 * 1024 * 1024;

        void onResourceRedirect(const net::Url&, u16) override {}
        void onResourceResponse(const net::Url&, u16 status, const net::HeaderList&) override;
        void onResourceData(const u8* data, usize length) override;
        void onResourceFinished(net::NetError error) override;
        void finish();

        EngineHost& m_host;
        Ref<PrivateSession> m_session;
        net::ResourceLoader m_loader;
        net::HeaderList m_headers;
        Vector<u8> m_data;
    };

    class IconFetch final : public net::ResourceClient {
    public:
        IconFetch(EngineHost& host, const page::Content& content);
        ~IconFetch();

        void startNext();
        bool isFinished() const { return m_finished; }

    private:
        static constexpr usize kMaximumSize = 512 * 1024;
        static constexpr usize kMaximumAttempts = 4;

        void onResourceRedirect(const net::Url&, u16) override {}
        void onResourceResponse(const net::Url&, u16 status, const net::HeaderList&) override;
        void onResourceData(const u8* data, usize length) override;
        void onResourceFinished(net::NetError error) override;
        void abandon();
        static void continueFetch(void* opaque);
        bool holdsImage() const;

        EngineHost& m_host;
        net::ResourceLoader m_loader;
        net::HeaderList m_headers;
        net::Url m_page;
        Vector<net::Url> m_addresses;
        Vector<u8> m_data;
        usize m_attempt { 0 };
        net::TimerId m_continuation;
        bool m_finished { false };
    };

    class Tab final : public page::PageClient {
    public:
        Tab(EngineHost& host, u32 id)
            : host(host)
            , id(id)
        {
        }

        page::PageClient* pageOpening(page::Page& source, bool popup, bool noopener) override;
        void pageClosed(page::Page&) override;
        void pageFocus(page::Page& focused) override;
        void pageNavigationStarted(const net::Url&) override;
        void pageContentChanged() override;
        void pageNavigationFinished(net::NetError result) override;
        void pageScrollRequested(float x, float y) override;
        void pageZoomRequested(const page::TouchZoom& zoom) override;
        bool pagePanStarted(const page::PanGesture& gesture) override;
        void pagePanMoved(u64 scroller, float x, float y) override;
        bool pageDownloadRequested(page::Page& source, page::DownloadRequest&& request) override;
        void pageOpenExternal(const net::Url& url) override;
        device::Access pageDeviceAccess() override { return { &host.m_devices, session ? &session->permissions : &host.m_permissions, id }; }
        bool pageDialog(script::DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result) override;
        void pageTextInput(page::TextInputState&& state) override;
        void pageChoices(page::ChoiceList&& list) override;
        void pageChooseFiles(page::FileRequest&& request) override;
        bool pageSupportsFullscreen() const override { return host.m_supportsFullscreen; }
        void pageMediaChanged(bool starts) override { host.m_memoryGuard.mediaChanged(starts); }
        bool pageFullscreenRequested(bool enter) override;
        void pageMiniAppEvent(u32 documentId, StringView name, StringView json) override;
        bool pageWantsDesktop(const net::Url& url) const override { return host.m_desktopSites.wantsDesktop(url.hostname(), static_cast<bool>(session)); }
        bool isActive() const { return host.m_active == this; }

        EngineHost& host;
        const u32 id;
        page::Page* page { nullptr };
        Ref<PrivateSession> session;
        u32 opener { 0 };
        bool scriptOpened { false };
        bool navigating { false };
        u32 scrollRequest { 0 };
        net::NetError error { net::NetError::None };
        net::NetError reportedError { net::NetError::None };
        Vector<char> reportedUrl;
        Vector<char> reportedTitle;
        bool reportedLoading { false };
        bool reportedBack { false };
        bool reportedForward { false };
    };

    struct RasterScene {
        Ref<paint::DisplayList> list;
        Ref<paint::Scene> composition;
        u32 documentId { 0 };
        u32 generation { 0 };
        u32 traceNavigation { 0 };
        u32 canvasColor { 0xffffffffu };
        float width { 0 };
        float height { 0 };
        float scrollX { 0 };
        float scrollY { 0 };
    };

    struct RasterRequest {
        Vector<TileCoordinate> tiles;
        TileViewport visible;
        u32 documentId { 0 };
        u32 generation { 0 };
        float scale { 1 };
        i32 size { 256 };

        void discardRendered(const TileImage& tile, usize cursor = 0)
        {
            if (generation != tile.generation || (documentId && documentId != tile.documentId)
                || scale != tile.scale || size != tile.size)
                return;
            TileCoordinate target { tile.column, tile.row, tile.fixed, tile.plane };
            for (usize i = tiles.size(); i > cursor; --i) {
                if (tiles[i - 1] == target)
                    tiles.remove(i - 1);
            }
        }
    };

    struct RasterTile {
        TileImage image {};
        paint::PixelRect dirty;
    };

    net::NetworkContext& networkOf(const Ref<PrivateSession>& session) { return session ? session->network : m_network; }
    u32 requestInterruption(u32 tab = 0);
    void rememberScripts(const Tab& tab);
    Tab& addTab(u32 id, bool isPrivate = false);
    Tab* findTab(u32 id) const;
    void activateTab(Tab* tab);
    void destroyTab(Tab& tab);
    void forgetTab(Tab& tab);
    void reportTab(Tab& tab);
    void reportTabIfChanged(Tab& tab);
    void scheduleFreezing();
    bool hasOpenedWindow(const Tab& tab) const;
    static void freezeBackgroundTabs(void* self);
    static void releaseForgottenTabs(void* self);
    void saveNetworkState();
    static void cookiesChanged(void*);
    static void saveCookies(void*);
    void downloadChanged(FileDownload& download) override;
    void deviceRequest(device::Request&& request) override;
    void removeDownloads(bool finishedOnly);
    void offerDownload(const Tab& tab, bool desktop, page::DownloadRequest&& request);
    void beginDownload(u32 id, const char* path);
    void removeOffer(u32 id);
    void fetchImage(const Command& command);
    void cancelImageFetch();
    void fetchIcon(const Command& command);
    void releaseIconFetches(bool finishedOnly);
    void sendFound(const Command& command);
    static void refreshWanted(void* opaque);
    void executeOnPage(page::Page& page, Command& command);
    void sendTarget(page::Page* page, const Command& command);

#if defined(__ANDROID__)
    static constexpr usize kRasterWorkers = 2;
#else
    static constexpr usize kRasterWorkers = 1;
#endif

    static void threadMain(void* self);
    static void runCommand(void* command);
    static void rasterMain(void* self);
    Command* createCommand(CommandType type);
    void postRelief(CommandType type, bool complete);
    void postNavigationCommand(CommandType type);
    void post(Command* command);
    void execute(Command& command);
    void waitForResume();
    void publishState();
    void publishScene(HostMessage&& message, RasterScene&& scene);
    void acceptScene(const PageState& state);
    void scheduleSceneExpiry(u64 now);
    static void sceneExpired(void* self);
    static RasterScene rasterScene(const PageState& state);
    bool claimWake();
    void runRaster();
    void stopRaster();
    bool renderTile(const RasterScene& scene, TileImage& tile, paint::PixelRect region, text::GlyphCache& glyphs, image::ImageCache& images, paint::RasterBuffers& buffers);
    void takeRasterTile(RasterTile& tile);
    void keepRasterTile(RasterTile&& tile);
    void clearRasterTiles();
    void purgeRasterTiles();
    void reclaimClosedPage();
    void relieveMemory(MemoryRelief relief, bool complete) override;
    void damageRasterTiles(const PageState& state);
    void push(HostMessage&& message);
    void storagePath(const char* name, char* output, usize capacity) const;

    HostListener& m_listener;
    const bool m_compositeFixed;
    const bool m_compositeLayers;
    paint::Compositor m_compositor;
    u32 m_composedDocument { 0 };
    u32 m_sceneGeneration { 0 };
    u32 m_postedPan { 0 };
    u32 m_finishedPan { 0 };
    net::TimerId m_sceneTimer;
    u64 m_nextSceneReport { 0 };
    bool m_notified { false };
    net::EventLoop m_loop;
    net::Resolver m_resolver;
    net::TlsClientConfig m_tls;
    net::NetworkThread m_transport;
    net::CookieJar m_cookies;
    net::HstsStore m_hsts;
    net::HttpCache m_cache;
    net::HttpCache m_bytecodeCache;
    net::NetworkContext m_network;
    text::FontContext m_fonts;
    script::ScriptRuntime m_scripts;
    DesktopSites m_desktopSites;
    device::PermissionStore m_permissions;
    device::Hub m_devices { *this };
    Ref<PrivateSession> m_privateSession;
    ImageFetch* m_imageFetch { nullptr };
    Vector<IconFetch*> m_iconFetches;
    Vector<DownloadOffer> m_offers;
    Vector<FileDownload*> m_downloads;
    u32 m_lastDownload { 0 };
    Vector<Tab*> m_tabs;
    Vector<Tab*> m_forgottenTabs;
    Tab* m_active { nullptr };
    u32 m_lastTab { kFirstTab };
    u32 m_postedActivation { 0 };
    u32 m_activation { 0 };
    u32 m_postedTarget { 0 };
    u32 m_postedFind { 0 };
    u32 m_postedArticle { 0 };
    bool m_visible { true };
    net::TimerId m_freezeTimer;
    net::TimerId m_cookieTimer;
    page::Screen m_screen;
    platform::Thread m_thread;
    platform::Thread m_rasterThreads[kRasterWorkers];
    platform::ConditionVariable m_rasterWake;
    RasterScene m_rasterScene;
    RasterRequest m_rasterRequest;
    RasterScene m_activeRasterScene;
    RasterRequest m_activeRasterRequest;
    usize m_activeRasterCursor { 0 };
    Vector<RasterTile> m_rasterTiles;
    Vector<RasterTile*> m_rasterJobs;
    u64 m_rasterPurgeEpoch { 0 };
    bool m_rasterPending { false };
    bool m_rasterClosing { false };
    platform::Mutex m_mutex;
    Vector<TabScripts> m_tabScripts;
    u32 m_targetTab { kFirstTab };
    platform::ConditionVariable m_dialogCondition;
    MemoryGuard m_memoryGuard { *this };
    Vector<char> m_dialogAnswer;
    platform::ConditionVariable m_resumeCondition;
    bool m_suspended { false };
    bool m_dialogWaiting { false };
    bool m_dialogAnswered { false };
    bool m_dialogAccepted { false };
    bool m_closing { false };
    Vector<HostMessage> m_messages;
    bool m_memoryLow { false };
    Command* m_releaseCommand { nullptr };
    usize m_pendingMiniAppEvents { 0 };
    Command* m_pendingScroll { nullptr };
    Command* m_pendingTouchMove { nullptr };
    Command* m_pendingSensors { nullptr };
    Vector<char> m_userAgent;
    Vector<char> m_acceptLanguage;
    char m_dataDirectory[512] {};
    char m_cacheDirectory[512] {};
    bool m_running { false };
    bool m_offersDownloads { false };
    bool m_supportsFullscreen { false };
    u32 m_acceptedScroll { 0 };
    u32 m_scrollRequest { 0 };
};

}
