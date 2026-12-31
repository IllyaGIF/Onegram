#pragma once

#include "net/content_decoder.h"
#include "net/cors.h"
#include "net/cookie_jar.h"
#include "net/fetch_metadata.h"
#include "net/http_cache.h"
#include "net/http_headers.h"
#include "net/http_transaction.h"
#include "net/network_thread.h"

namespace mh::net {

struct ResourceTiming {
    u64 start { 0 };
    u64 fetchStart { 0 };
    u64 redirectEnd { 0 };
    u64 requestStart { 0 };
    u64 responseStart { 0 };
    u64 end { 0 };
    u64 encodedSize { 0 };
    u64 decodedSize { 0 };
    u64 transferSize { 0 };
    HttpProtocol protocol { HttpProtocol::None };
    bool allowed { false };
    Vector<char, Pool::Network> serverTiming;

    ResourceTiming clone() const
    {
        ResourceTiming copy;
        copy.start = start;
        copy.fetchStart = fetchStart;
        copy.redirectEnd = redirectEnd;
        copy.requestStart = requestStart;
        copy.responseStart = responseStart;
        copy.end = end;
        copy.encodedSize = encodedSize;
        copy.decodedSize = decodedSize;
        copy.transferSize = transferSize;
        copy.protocol = protocol;
        copy.allowed = allowed;
        copy.serverTiming.append(serverTiming.data(), serverTiming.size());
        return copy;
    }
};

class ResourceClient {
public:
    virtual void onResourceRedirect(const Url& target, u16 status) = 0;
    virtual void onResourceResponse(const Url& url, u16 status, const HeaderList& headers) = 0;
    virtual void onResourceData(const u8* data, usize length) = 0;
    virtual void onResourceFinished(NetError error) = 0;
    virtual void onResourceTiming(const Url&, const ResourceTiming&) {}

protected:
    ~ResourceClient() = default;
};

enum class CacheMode : u8 {
    Default,
    NoStore,
    Reload,
    NoCache,
    ForceCache,
    OnlyIfCached,
};

struct LoadOptions {
    HttpMethod method { HttpMethod::Get };
    StringView methodName;
    CacheMode cacheMode { CacheMode::Default };
    RequestDestination destination { RequestDestination::Empty };
    RequestMode mode { RequestMode::NoCors };
    CredentialsMode credentials { CredentialsMode::Include };
    RedirectMode redirect { RedirectMode::Follow };
    ReferrerPolicy referrerPolicy { ReferrerPolicy::StrictOriginWhenCrossOrigin };
    bool topLevelNavigation { false };
    bool userActivated { false };
    bool streamingResponse { false };
    bool crossSiteCookies { false };
    bool upgradeInsecure { false };
    bool forcesPreflight { false };
    bool streamedBody { false };
    const Url* siteForCookies { nullptr };
    const Url* initiator { nullptr };
    const Url* referrer { nullptr };
    const HeaderList* headers { nullptr };
    StringView lastEventId;
    StringView userAgent;
    const u8* body { nullptr };
    usize bodyLength { 0 };
    Ref<BlobUrlEntry> blobEntry;
    Delivery delivery { Delivery::BetweenScripts };
    u32 traceNavigation { 0 };
    LoadGroup* group { nullptr };
    bool reconnects { false };
    bool prefetch { false };
};

void prepareConnection(NetworkContext& context, const Url& url, const Url& initiator, const Url& site, bool upgradeInsecure, ConnectionHint hint);

class ResourceLoader final : private HttpClientDelegate, private DecodedSink, private LoadGroup::Member {
public:
    ResourceLoader(NetworkContext& context, ResourceClient& client);
    ~ResourceLoader();

    ResourceLoader(const ResourceLoader&) = delete;
    ResourceLoader& operator=(const ResourceLoader&) = delete;

    bool start(const Url& url, const LoadOptions& options);
    void cancel();
    void setReadPaused(bool paused);
    void setClient(ResourceClient& client) { m_client = &client; }
    void setUserAgent(StringView userAgent);
    void detachFromGroup();
    bool isActive() const { return m_active; }

    const Url& url() const { return m_url; }
    const HeaderList& responseHeaders() const { return m_headers; }
    HttpMethod method() const { return m_method; }
    const Vector<u8, Pool::Network>& requestBody() const { return m_body; }
    StringView requestContentType() const { return m_extraHeaders.get("content-type"); }
    const Url& initiator() const { return m_initiator; }
    const Ref<BlobUrlEntry>& blobEntry() const { return m_blob; }
    const Url& responseOrigin() const { return m_blob ? m_blob->origin() : m_url; }
    u32 redirectCount() const { return m_redirects; }
    const ResourceTiming& timing() const { return m_timing; }
    usize uploadedBytes() const { return m_transaction.uploadedBytes(); }
    bool lastHopReusedConnection() const { return m_transaction.wasReused(); }
    HttpProtocol lastHopProtocol() const { return m_fromCache ? HttpProtocol::None : m_transaction.protocol(); }
    bool lastHopFromCache() const { return m_fromCache; }
    bool lastHopRevalidated() const { return m_revalidated; }
    ResponseType responseType() const { return m_responseType; }
    StringView statusText() const { return StringView(m_statusText.data(), m_statusText.size()); }
    StringView requestReferrer() const { return m_requestHeaders.get("referer"); }
    bool usesCredentials() const;

    static constexpr u32 kMaximumRedirects = 20;
    static constexpr usize kCacheReadChunk = 32 * 1024;

private:
    void onResponseStart(u16 status, StringView reason) override;
    void onResponseHeader(StringView name, StringView value) override;
    void onResponseHeadersComplete() override;
    void onResponseData(const u8* data, usize length) override;
    void onTransactionComplete(NetError error) override;
    void onDecodedData(const u8* data, usize length) override;
    bool shouldPauseDecoded() const override { return m_readPaused; }

    static void followRedirect(void* self);
    static void deliverDataUrl(void* self);
    static void deliverBlobHeaders(void* self);
    static void deliverBlobBody(void* self);
    static void restartHop(void* self);
    static void deliverCachedHeaders(void* self);
    static void deliverCachedBody(void* self);
    static void reportCacheMiss(void* self);
    static void reportPolicyFailure(void* self);
    static void resumeDecoded(void* self);

    struct HeldTask {
        TimerId* timer;
        Task task;
    };

    void groupHeld() override;
    void groupReleased() override;
    void dropConnection() override;
    static void reportDropped(void* self);
    bool holdTask(TimerId& timer, Task task);
    TimerId scheduleIO(Task task);
    bool startHop();
    bool lookupCache();
    bool startNetwork();
    void beginCacheDelivery();
    void bodyFinished(NetError error);
    void buildCacheKey();
    void addContextHeaders(HeaderList& headers);
    void buildRequestHeaders();
    void rewriteForRedirect();
    bool cacheUsable() const;
    bool isFresh(const CacheMetadata& metadata) const;
    bool isServedStale(const CacheMetadata& metadata) const;
    void refreshInBackground();
    bool responseBlocked() const;
    bool varyMatches(const CacheMetadata& metadata) const;
    StringView requestHeaderValue(StringView name) const;
    void collectVary(HeaderList& vary) const;
    void maybeStore();
    void revalidated();
    void closeCacheReader();
    void releaseCacheBuffer();
    void discardCacheWriter();
    void cancelTimers();
    CookieContext cookieContext() const;
    void complete(NetError error);
    void deliverResponse();
    void resumeSource();
    void handleDecodeStatus(DecodeStatus status);
    bool isRedirectStatus() const;
    StringView methodText() const { return m_method == HttpMethod::Other ? StringView(m_methodName.data(), m_methodName.size()) : methodName(m_method); }
    bool needsPreflight() const;
    void buildPreflightKey(Vector<char, Pool::Network>& key) const;
    void addAuthorization();
    bool answerAuthentication();
    bool preflightAllowed() const;
    void buildPreflightHeaders();

    NetworkContext& m_context;
    ResourceClient* m_client;
    NetworkTransaction m_transaction;
    u32 m_traceRequest { 0 };
    ContentDecoder m_decoder;
    HeaderList m_headers;
    HeaderList m_requestHeaders;
    HeaderList m_extraHeaders;
    HeaderList m_preflightHeaders;
    Vector<char, Pool::Network> m_origin;
    Vector<char, Pool::Network> m_lastEventId;
    Vector<char, Pool::Network> m_userAgent;
    Vector<u8, Pool::Network> m_body;
    Vector<char, Pool::Network> m_referrerValue;
    Vector<char, Pool::Network> m_cookieHeader;
    Vector<char, Pool::Network> m_cacheKey;
    Url m_siteForCookies;
    Url m_initiator;
    Url m_referrer;
    Url m_url;
    Url m_pendingRedirect;
    Url m_timingUrl;
    ResourceTiming m_timing;
    bool m_timingAllowed { true };
    Ref<BlobUrlEntry> m_blob;
    usize m_blobOffset { 0 };
    usize m_blobEnd { 0 };
    CacheReader* m_cacheReader { nullptr };
    CacheWriter* m_cacheWriter { nullptr };
    u8* m_cacheBuffer { nullptr };
    TimerId m_redirectTimer;
    TimerId m_dataTimer;
    TimerId m_retryTimer;
    TimerId m_cacheTimer;
    TimerId m_decodeTimer;
    Vector<HeldTask, Pool::Network> m_heldTasks;
    i64 m_requestTime { 0 };
    HttpMethod m_method { HttpMethod::Get };
    Vector<char, Pool::Network> m_methodName;
    bool m_forcesPreflight { false };
    bool m_streamedBody { false };
    CacheMode m_cacheMode { CacheMode::Default };
    RequestDestination m_destination { RequestDestination::Empty };
    RequestMode m_mode { RequestMode::NoCors };
    CredentialsMode m_credentials { CredentialsMode::Include };
    RedirectMode m_redirectMode { RedirectMode::Follow };
    ResponseType m_responseType { ResponseType::Basic };
    ReferrerPolicy m_referrerPolicy { ReferrerPolicy::StrictOriginWhenCrossOrigin };
    FetchSite m_site { FetchSite::None };
    NetError m_bodyError { NetError::None };
    u32 m_redirects { 0 };
    u16 m_status { 0 };
    Vector<char, Pool::Network> m_statusText;
    bool m_topLevelNavigation { false };
    bool m_userActivated { false };
    bool m_hasBody { false };
    bool m_redirecting { false };
    bool m_crossOriginRedirect { false };
    bool m_corsTainted { false };
    bool m_opaqueOrigin { false };
    bool m_preflighting { false };
    bool m_preflightApproved { false };
    bool m_suppressBody { false };
    bool m_active { false };
    bool m_responsePending { false };
    bool m_brotliDisabled { false };
    bool m_retryingWithoutBrotli { false };
    bool m_authenticated { false };
    bool m_authenticating { false };
    bool m_bypassCache { false };
    bool m_fromCache { false };
    bool m_revalidating { false };
    bool m_revalidated { false };
    bool m_serveAfterRevalidation { false };
    bool m_restartWithoutCache { false };
    bool m_inCacheDelivery { false };
    bool m_deliveredBody { false };
    bool m_readPaused { false };
    Delivery m_delivery { Delivery::BetweenScripts };
    bool m_streamingResponse { false };
    bool m_crossSiteCookies { false };
    bool m_upgradeInsecure { false };
    bool m_finishPending { false };
    bool m_reconnects { false };
    bool m_prefetch { false };
};

}
