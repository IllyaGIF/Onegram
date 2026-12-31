#pragma once

#include "net/blob_url.h"
#include "net/connect_race.h"
#include "net/connection_pool.h"
#include "net/event_loop.h"
#include "net/fetch_metadata.h"
#include "net/http1_parser.h"
#include "net/http2_session.h"
#include "net/http_headers.h"
#include "net/authentication.h"
#include "net/preflight_cache.h"
#include "net/resolver.h"
#include "net/tls.h"
#include "net/url.h"

namespace mh::net {

enum class NetError : u8 {
    None,
    InvalidUrl,
    UnsupportedScheme,
    NameNotResolved,
    ConnectionFailed,
    TlsHandshakeFailed,
    CertificateInvalid,
    CertificateExpired,
    CertificateNotYetValid,
    CertificateHostnameMismatch,
    CertificateUntrusted,
    ConnectionClosed,
    ProtocolError,
    TimedOut,
    Aborted,
    OutOfMemory,
    TooManyRedirects,
    InvalidRedirect,
    ContentDecodingFailed,
    CacheMiss,
    CacheReadFailed,
    AccessDenied,
};

const char* describeNetError(NetError error);
StringView defaultAcceptHeader();
StringView acceptEncodingHeader(bool secure, bool allowBrotli);

class CookieJar;
class HstsStore;
class HttpCache;
class NetworkThread;

struct LoadOptions;
class ResourceLoader;
struct NetworkContext;

class DetachedLoads {
public:
    DetachedLoads() = default;
    ~DetachedLoads();

    DetachedLoads(const DetachedLoads&) = delete;
    DetachedLoads& operator=(const DetachedLoads&) = delete;

    void refresh(NetworkContext& context, const Url& url, const LoadOptions& options);
    void adopt(NetworkContext& context, ResourceLoader* loader);

private:
    struct Entry;

    static constexpr u32 kMaximumRefreshes = 8;

    Entry* m_first { nullptr };
};

class RequestFilter {
public:
    virtual bool allowsRequest(const Url& url, const Url& site, RequestDestination destination) = 0;

protected:
    ~RequestFilter() = default;
};

struct NetworkContext {
    EventLoop& loop;
    Resolver& resolver;
    TlsClientConfig& tls;
    ConnectionPool& pool;
    StringView userAgent;
    StringView acceptLanguage;
    CookieJar* cookies { nullptr };
    HstsStore* hsts { nullptr };
    HttpCache* cache { nullptr };
    BlobUrlStore blobUrls {};
    NetworkThread* transport { nullptr };
    HttpCache* bytecodeCache { nullptr };
    RequestFilter* filter { nullptr };
    PreflightCache preflights {};
    AuthenticationCache authentication {};
    DetachedLoads detached {};
};

class HttpClientDelegate : public HttpResponseSink {
public:
    virtual void onTransactionComplete(NetError error) = 0;
    virtual void onBodySent(usize) { }

protected:
    ~HttpClientDelegate() = default;
};

enum class HttpMethod : u8 {
    Get,
    Head,
    Post,
    Put,
    Delete,
    Patch,
    Options,
    Other,
};

StringView methodName(HttpMethod method);
bool isSafeMethod(HttpMethod method);
bool methodExpectsBody(HttpMethod method);

enum class HttpProtocol : u8 {
    None,
    Http1,
    Http2,
};

struct HttpRequestOptions {
    const HeaderList* headers { nullptr };
    StringView methodName;
    StringView accept;
    StringView userAgent;
    const u8* body { nullptr };
    usize bodyLength { 0 };
    bool hasBody { false };
    bool allowBrotli { true };
    u8 urgency { kDefaultUrgency };
    bool connectOnly { false };
    Delivery delivery { Delivery::BetweenScripts };
    u32 traceRequest { 0 };
};

class HttpTransaction final : private IoHandler, private ConnectionWaiter, private ConnectRaceDelegate, private Http2StreamClient {
public:
    HttpTransaction(NetworkContext& context, HttpClientDelegate& delegate);
    ~HttpTransaction();

    HttpTransaction(const HttpTransaction&) = delete;
    HttpTransaction& operator=(const HttpTransaction&) = delete;

    static bool supports(const Url& url);

    bool start(const Url& url, HttpMethod method, const HttpRequestOptions& options = HttpRequestOptions());
    void cancel();
    void setReadPaused(bool paused);

    bool isActive() const { return m_phase != Phase::Idle && m_phase != Phase::Finished; }
    u64 requestStart() const { return m_requestStart; }
    bool wasReused() const { return m_reused; }
    HttpProtocol protocol() const { return m_protocol; }
    StringView tlsVersion() const { return m_tlsVersion; }
    StringView tlsCipherSuite() const { return m_tlsCipherSuite; }

    static constexpr u32 kMaximumRetries = 3;

private:
    enum class Phase : u8 {
        Idle,
        Acquiring,
        WaitingForSlot,
        Resolving,
        Connecting,
        Handshaking,
        Sending,
        Receiving,
        Streaming,
        Finished,
    };

    void onIoReady(bool readable, bool writable, bool failed) override;
    void onConnectionSlotAvailable() override;
    void onConnectWon(platform::TcpSocket& socket) override;
    void onConnectFailed(bool timedOut) override;
    void reportBodySent(usize total);
    void onStreamResponseStart(u16 status) override;
    void onStreamHeader(StringView name, StringView value) override;
    void onStreamHeadersComplete() override;
    void onStreamData(const u8* data, usize length) override;
    void onStreamBodySent(usize length) override;
    void onStreamClosed(StreamEnd end) override;

    static void resolved(void* context, ResolveResult& result);
    static void timerFired(void* context);
    static void acquireLater(void* context);
    static void resumeReading(void* context);

    StringView key() const { return StringView(m_key.data(), m_key.size()); }
    void acquire();
    bool openFreshConnection();
    void connectionEstablished();
    void continueHandshake();
    void finishTlsFailure();
    void attachSession(HttpConnection* session, bool reused);
    bool submitStream();
    void beginSending();
    void continueSending();
    void continueReceiving();
    bool retry();
    void scheduleAcquire();
    bool overridesHeader(StringView name) const;
    void buildHttp1Request();
    void armTimer(u32 milliseconds);
    void touch();
    void finish(NetError error);
    void detachStream();
    void dropConnection();
    void releaseReadBuffer();
    void watchFor(bool read, bool write);
    void noteTls(HttpConnection* connection);

    NetworkContext& m_context;
    HttpClientDelegate& m_delegate;
    Http1ResponseParser m_parser;
    Phase m_phase { Phase::Idle };
    Resolver::Request* m_resolveRequest { nullptr };
    ConnectRace m_race;
    HttpConnection* m_connection { nullptr };
    HttpConnection* m_session { nullptr };
    i32 m_streamId { 0 };
    const HeaderList* m_extraHeaders { nullptr };
    const u8* m_body { nullptr };
    usize m_bodyLength { 0 };
    usize m_bodySent { 0 };
    StringView m_accept;
    StringView m_userAgent;
    Vector<char, Pool::Network> m_host;
    Vector<char, Pool::Network> m_key;
    Vector<char, Pool::Network> m_authority;
    Vector<char, Pool::Network> m_target;
    Vector<char, Pool::Network> m_request;
    usize m_requestSent { 0 };
    u8* m_readBuffer { nullptr };
    TimerId m_timer;
    TimerId m_resumeTimer;
    u64 m_lastActivity { 0 };
    u64 m_requestStart { 0 };
    StringView m_tlsVersion;
    StringView m_tlsCipherSuite;
    u16 m_port { 0 };
    u8 m_retries { 0 };
    Vector<char, Pool::Network> m_method;
    HttpProtocol m_protocol { HttpProtocol::None };
    u32 m_traceRequest { 0 };
    u32 m_traceNavigation { 0 };
    bool m_secure { false };
    bool m_head { false };
    bool m_hasBody { false };
    bool m_connectOnly { false };
    bool m_allowBrotli { true };
    u8 m_urgency { kDefaultUrgency };
    bool m_reused { false };
    bool m_receivedAny { false };
    bool m_reusableOnComplete { false };
    bool m_feeding { false };
    bool m_readPaused { false };
};

}
