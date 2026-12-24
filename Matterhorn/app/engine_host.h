#pragma once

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
    bool canGoBack;
    bool canGoForward;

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
    MiniAppEvent,
};

struct HostMessage {
    MessageType type;
    PageState state;
    TileImage tile;
    u32 scrollDocumentId;
    float x;
    float y;
    page::TouchZoom zoom;
    u32 zoomDocumentId;
    script::DialogKind dialog;
    Vector<char> text;
    Vector<char> defaultText;
    page::TextInputState textInput;
    u32 miniAppDocumentId { 0 };
    Vector<char> miniAppEventName;
    Vector<char> miniAppEventData;
    page::PanGesture pan;
    u32 panDocumentId { 0 };
};

class HostListener {
public:
    virtual void hostHasMessages() = 0;

protected:
    ~HostListener() = default;
};

class EngineHost final : private page::PageClient {
public:
    explicit EngineHost(HostListener& listener, bool compositeFixed = false, bool compositeLayers = false);
    ~EngineHost();

    EngineHost(const EngineHost&) = delete;
    EngineHost& operator=(const EngineHost&) = delete;

    bool start(const char* dataDirectory, const char* cacheDirectory, StringView userAgent, StringView acceptLanguage, const page::Screen& screen);
    void shutdown();

    void loadInput(StringView input);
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
    void setScrollPosition(float x, float y, u32 documentId = 0, u64 scroller = 0);
    u32 finishPan(u32 documentId);
    void startPan(u32 documentId, u32 identifier, u64 scroller, bool horizontal);
    void answerDialog(bool accepted, StringView text);
    void editTextInput(u32 documentId, u32 session, u32 revision, StringView value, u32 start, u32 end, bool finish, bool submit);
    void requestTiles(u32 generation, float scale, i32 size, const TileCoordinate* tiles, u32 count, u32 documentId = 0, TileViewport visible = {});
    void purgeMemory();
    void persist();

    void takeMessages(Vector<HostMessage>& output, bool acceptScene = true);
    static void releaseTile(TileImage& tile);
    static void releaseTilePixels(u32* pixels);

    static constexpr usize kThreadStackSize = script::ScriptRuntime::kThreadStackSize;
    static constexpr usize kDiskCacheCapacity = 24 * 1024 * 1024;
    static constexpr usize kImageCacheBudget = 16 * 1024 * 1024;
    static constexpr usize kRasterTileCapacity = 40;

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
        FinishPan,
        StartPan,
        Purge,
        Persist,
        Quit,
        TextInput,
        DialogKey,
        LaunchMiniApp,
        SendMiniAppEvent,
    };

    struct Command {
        EngineHost* host;
        CommandType type;
        page::Screen screen;
        float x;
        float y;
        Vector<char> text;
        Vector<page::TouchInput> contacts;
        Vector<char> miniAppEventName;
        page::TouchPhase touchPhase { page::TouchPhase::Cancel };
        u32 interruption { 0 };
        u32 documentId { 0 };
        u64 scroller { 0 };
        u32 contact { 0 };
        u32 pan { 0 };
        bool horizontal { false };
        u32 session { 0 };
        u32 revision { 0 };
        u32 selectionStart { 0 };
        u32 selectionEnd { 0 };
        bool visible { true };
        bool finish { false };
        bool submit { false };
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

    void pageFocus(page::Page&) override;
    void pageNavigationStarted(const net::Url& url) override;
    void pageContentChanged() override;
    void pageNavigationFinished(net::NetError error) override;
    void pageScrollRequested(float x, float y) override;
    void pageZoomRequested(const page::TouchZoom& zoom) override;
    bool pagePanStarted(const page::PanGesture& gesture) override;
    void pagePanMoved(u64 scroller, float x, float y) override;
    void pageOpenExternal(const net::Url& url) override;
    bool pageDialog(script::DialogKind kind, StringView message, StringView defaultValue, Vector<char>& result) override;
    void pageTextInput(page::TextInputState&& state) override;
    void pageMiniAppEvent(u32, StringView, StringView) override;

#if defined(__ANDROID__)
    static constexpr usize kRasterWorkers = 2;
#else
    static constexpr usize kRasterWorkers = 1;
#endif

    static void threadMain(void* self);
    static void runCommand(void* command);
    static void rasterMain(void* self);
    Command* createCommand(CommandType type);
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
    page::Page m_page;
    page::Page* m_activePage { &m_page };
    page::Screen m_initialScreen;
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
    platform::ConditionVariable m_dialogCondition;
    Vector<char> m_dialogAnswer;
    platform::ConditionVariable m_resumeCondition;
    bool m_suspended { false };
    bool m_dialogWaiting { false };
    bool m_dialogAnswered { false };
    bool m_dialogAccepted { false };
    bool m_closing { false };
    Vector<HostMessage> m_messages;
    usize m_pendingMiniAppEvents { 0 };
    Command* m_pendingScroll { nullptr };
    Command* m_pendingTouchMove { nullptr };
    Vector<char> m_userAgent;
    Vector<char> m_acceptLanguage;
    char m_dataDirectory[512] {};
    char m_cacheDirectory[512] {};
    bool m_running { false };
};

}
