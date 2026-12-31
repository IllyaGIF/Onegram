#include "net/http_transaction.h"
#include "platform/clock.h"

#include "base/memory.h"
#include "platform/trace.h"

#include <stdio.h>
#include <string.h>

namespace mh::net {

namespace {

constexpr usize kReadBufferSize = 8 * 1024;
constexpr u32 kHandshakeTimeout = 20000;
constexpr u32 kIdleTimeout = 30000;

void appendText(Vector<char, Pool::Network>& buffer, StringView text)
{
    if (!text.isEmpty())
        buffer.append(text.data(), text.length());
}

bool isSafeHeaderText(StringView text)
{
    for (char c : text) {
        if (c == '\r' || c == '\n' || c == '\0')
            return false;
    }
    return true;
}

bool isConnectionSpecific(StringView name)
{
    return name.equalsIgnoringAsciiCase("connection") || name.equalsIgnoringAsciiCase("keep-alive") || name.equalsIgnoringAsciiCase("proxy-connection") || name.equalsIgnoringAsciiCase("transfer-encoding") || name.equalsIgnoringAsciiCase("upgrade") || name.equalsIgnoringAsciiCase("host") || name.equalsIgnoringAsciiCase("te");
}

constexpr usize kMaximumHttp2Fields = 128;

}

StringView methodName(HttpMethod method)
{
    switch (method) {
    case HttpMethod::Get:
        return "GET";
    case HttpMethod::Head:
        return "HEAD";
    case HttpMethod::Post:
        return "POST";
    case HttpMethod::Put:
        return "PUT";
    case HttpMethod::Delete:
        return "DELETE";
    case HttpMethod::Patch:
        return "PATCH";
    case HttpMethod::Options:
        return "OPTIONS";
    case HttpMethod::Other:
        break;
    }
    return StringView();
}

bool isSafeMethod(HttpMethod method)
{
    return method == HttpMethod::Get || method == HttpMethod::Head || method == HttpMethod::Options;
}

bool methodExpectsBody(HttpMethod method)
{
    return method == HttpMethod::Post || method == HttpMethod::Put || method == HttpMethod::Patch;
}

StringView defaultAcceptHeader()
{
    return "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8";
}

StringView acceptEncodingHeader(bool secure, bool allowBrotli)
{
    return secure && allowBrotli ? StringView("gzip, deflate, br") : StringView("gzip, deflate");
}

const char* describeNetError(NetError error)
{
    switch (error) {
    case NetError::None:
        return "ok";
    case NetError::InvalidUrl:
        return "invalid url";
    case NetError::UnsupportedScheme:
        return "unsupported scheme";
    case NetError::NameNotResolved:
        return "name not resolved";
    case NetError::ConnectionFailed:
        return "connection failed";
    case NetError::TlsHandshakeFailed:
        return "tls handshake failed";
    case NetError::CertificateInvalid:
        return "certificate invalid";
    case NetError::CertificateExpired:
        return "certificate expired; check the device date";
    case NetError::CertificateNotYetValid:
        return "certificate not yet valid; check the device date";
    case NetError::CertificateHostnameMismatch:
        return "certificate hostname mismatch";
    case NetError::CertificateUntrusted:
        return "certificate chain is not trusted";
    case NetError::ConnectionClosed:
        return "connection closed";
    case NetError::ProtocolError:
        return "protocol error";
    case NetError::TimedOut:
        return "timed out";
    case NetError::Aborted:
        return "aborted";
    case NetError::OutOfMemory:
        return "out of memory";
    case NetError::TooManyRedirects:
        return "too many redirects";
    case NetError::InvalidRedirect:
        return "invalid redirect";
    case NetError::ContentDecodingFailed:
        return "content decoding failed";
    case NetError::CacheMiss:
        return "cache miss";
    case NetError::CacheReadFailed:
        return "cache read failed";
    case NetError::AccessDenied:
        return "request blocked by origin policy";
    }
    return "unknown";
}

HttpTransaction::HttpTransaction(NetworkContext& context, HttpClientDelegate& delegate)
    : m_context(context)
    , m_delegate(delegate)
    , m_parser(delegate)
    , m_race(context.loop, *this)
{
}

HttpTransaction::~HttpTransaction()
{
    if (m_resolveRequest)
        m_context.resolver.cancel(m_resolveRequest);
    m_context.pool.cancelWait(this);
    m_context.loop.cancel(m_timer);
    m_context.loop.cancel(m_resumeTimer);
    detachStream();
    dropConnection();
    releaseReadBuffer();
}

bool HttpTransaction::overridesHeader(StringView name) const
{
    return m_extraHeaders && m_extraHeaders->contains(name);
}

void HttpTransaction::buildHttp1Request()
{
    m_request.clear();
    appendText(m_request, StringView(m_method.data(), m_method.size()));
    m_request.push(' ');
    appendText(m_request, StringView(m_target.data(), m_target.size()));
    appendText(m_request, " HTTP/1.1\r\nHost: ");
    appendText(m_request, StringView(m_authority.data(), m_authority.size()));
    appendText(m_request, "\r\nUser-Agent: ");
    appendText(m_request, m_userAgent);
    if (!overridesHeader("accept")) {
        appendText(m_request, "\r\nAccept: ");
        appendText(m_request, m_accept);
    }
    appendText(m_request, "\r\n");
    if (m_hasBody) {
        char length[32];
        int written = snprintf(length, sizeof(length), "Content-Length: %llu\r\n", static_cast<unsigned long long>(m_bodyLength));
        m_request.append(length, static_cast<usize>(written));
    }
    if (!m_context.acceptLanguage.isEmpty() && !overridesHeader("accept-language")) {
        appendText(m_request, "Accept-Language: ");
        appendText(m_request, m_context.acceptLanguage);
        appendText(m_request, "\r\n");
    }
    appendText(m_request, "Accept-Encoding: ");
    appendText(m_request, overridesHeader("range") ? StringView("identity") : acceptEncodingHeader(m_secure, m_allowBrotli));
    appendText(m_request, "\r\nConnection: keep-alive\r\n");
    if (m_extraHeaders) {
        for (usize index = 0; index < m_extraHeaders->size(); ++index) {
            StringView name = m_extraHeaders->name(index);
            StringView value = m_extraHeaders->value(index);
            if (name.isEmpty() || !isSafeHeaderText(name) || !isSafeHeaderText(value) || isConnectionSpecific(name) || name.equalsIgnoringAsciiCase("content-length"))
                continue;
            appendText(m_request, name);
            appendText(m_request, ": ");
            appendText(m_request, value);
            appendText(m_request, "\r\n");
        }
    }
    appendText(m_request, "\r\n");
    m_requestSent = 0;
    m_bodySent = 0;
}

bool HttpTransaction::supports(const Url& url)
{
    if (!url.isValid() || (url.scheme() != StringView("https") && url.scheme() != StringView("http")))
        return false;
    HostKind kind = url.hostKind();
    return kind == HostKind::Domain || kind == HostKind::Ipv4 || kind == HostKind::Ipv6;
}

bool HttpTransaction::start(const Url& url, HttpMethod method, const HttpRequestOptions& options)
{
    MH_CHECK(m_phase == Phase::Idle || m_phase == Phase::Finished);
    if (!supports(url))
        return false;
    m_secure = url.scheme() == StringView("https");
    HostKind kind = url.hostKind();

    StringView hostname = url.hostname();
    if (kind == HostKind::Ipv6)
        hostname = hostname.substring(1, hostname.length() - 2);
    m_host.clear();
    appendText(m_host, hostname);
    m_port = static_cast<u16>(url.effectivePort());
    char port[8];
    int portLength = snprintf(port, sizeof(port), "%u", static_cast<unsigned>(m_port));
    m_key.clear();
    appendText(m_key, url.scheme());
    appendText(m_key, "://");
    appendText(m_key, hostname);
    m_key.push(':');
    m_key.append(port, static_cast<usize>(portLength));
    m_authority.clear();
    appendText(m_authority, url.host());
    m_target.clear();
    StringView target = url.pathAndQuery();
    appendText(m_target, target.isEmpty() ? StringView("/") : target);

    m_requestStart = 0;
    m_method.clear();
    appendText(m_method, method == HttpMethod::Other ? options.methodName : methodName(method));
    m_head = method == HttpMethod::Head;
    m_allowBrotli = options.allowBrotli;
    m_urgency = options.urgency;
    m_connectOnly = options.connectOnly;
    m_extraHeaders = options.headers;
    m_accept = options.accept.isEmpty() ? defaultAcceptHeader() : options.accept;
    m_userAgent = options.userAgent.isEmpty() ? m_context.userAgent : options.userAgent;
    m_body = options.body;
    m_bodyLength = options.body ? options.bodyLength : 0;
    m_hasBody = options.hasBody || m_bodyLength || methodExpectsBody(method);
    m_request.clear();
    m_parser.reset(m_head);
    m_protocol = HttpProtocol::None;
    m_tlsVersion = StringView();
    m_tlsCipherSuite = StringView();
    m_reused = false;
    m_retries = 0;
    m_receivedAny = false;
    m_readPaused = false;
    m_reusableOnComplete = false;
    m_phase = Phase::Acquiring;
    m_traceRequest = options.traceRequest;
    m_traceNavigation = platform::trace::requestNavigation(m_traceRequest);
    platform::trace::requestStage(m_traceRequest, "pool.acquire");
    scheduleAcquire();
    return true;
}

void HttpTransaction::scheduleAcquire()
{
    m_context.loop.cancel(m_timer);
    m_timer = m_context.loop.schedule(0, &acquireLater, this);
}

void HttpTransaction::acquireLater(void* context)
{
    HttpTransaction* self = static_cast<HttpTransaction*>(context);
    self->m_timer = TimerId();
    if (self->m_phase == Phase::Acquiring)
        self->acquire();
}

void HttpTransaction::acquire()
{
    platform::trace::requestStage(m_traceRequest, "pool.acquire");
    m_phase = Phase::Acquiring;
    if (HttpConnection* session = m_context.pool.findSession(key())) {
        attachSession(session, true);
        return;
    }
    m_connection = m_context.pool.takeIdle(key());
    if (m_connection) {
        m_reused = true;
        m_protocol = HttpProtocol::Http1;
        m_connection->markUsed();
        noteTls(m_connection);
        beginSending();
        return;
    }
    if (m_context.pool.shouldAwaitPending(key())) {
        platform::trace::requestStage(m_traceRequest, "pool.wait_pending");
        platform::trace::event("pool.wait", m_traceNavigation, "req=%u live=%u idle=%u h2_sessions=%u waiting=%u", m_traceRequest, static_cast<unsigned>(m_context.pool.liveCount()), static_cast<unsigned>(m_context.pool.idleCount()), static_cast<unsigned>(m_context.pool.sessionCount()), static_cast<unsigned>(m_context.pool.waitingCount()));
        m_phase = Phase::WaitingForSlot;
        m_context.pool.wait(key(), this, m_urgency);
        return;
    }
    if (!openFreshConnection())
        finish(NetError::OutOfMemory);
}

bool HttpTransaction::openFreshConnection()
{
    if (m_connectOnly && (m_context.pool.liveCount(key()) || m_context.pool.liveCount() >= ConnectionPool::kMaximumLive / 2)) {
        finish(NetError::None);
        return true;
    }
    m_connection = m_context.pool.createConnection(key());
    if (!m_connection) {
        platform::trace::requestStage(m_traceRequest, "pool.wait_slot");
        platform::trace::event("pool.wait", m_traceNavigation, "req=%u live=%u host_live=%u waiting=%u", m_traceRequest, static_cast<unsigned>(m_context.pool.liveCount()), static_cast<unsigned>(m_context.pool.liveCount(key())), static_cast<unsigned>(m_context.pool.waitingCount()));
        m_phase = Phase::WaitingForSlot;
        m_context.loop.cancel(m_timer);
        m_timer = TimerId();
        m_context.pool.wait(key(), this, m_urgency);
        return true;
    }
    m_reused = false;
    m_connection->markUsed();
    m_phase = Phase::Resolving;
    platform::trace::requestStage(m_traceRequest, "dns");
    m_resolveRequest = m_context.resolver.resolve(StringView(m_host.data(), m_host.size()), m_port, m_context.loop, &resolved, this);
    if (!m_resolveRequest) {
        dropConnection();
        return false;
    }
    armTimer(kHandshakeTimeout);
    return true;
}

void HttpTransaction::onConnectionSlotAvailable()
{
    if (m_phase != Phase::WaitingForSlot)
        return;
    acquire();
}

void HttpTransaction::cancel()
{
    finish(NetError::Aborted);
}

void HttpTransaction::setReadPaused(bool paused)
{
    if (paused == m_readPaused || !isActive())
        return;
    m_readPaused = paused;
    if (m_phase == Phase::Streaming && m_session && m_streamId > 0)
        m_session->http2()->setReadPaused(m_streamId, paused);
    if (paused) {
        m_context.loop.cancel(m_timer);
        m_timer = TimerId();
        if (m_phase == Phase::Receiving && m_connection)
            m_context.loop.unwatch(m_connection->socket().descriptor());
    } else {
        touch();
        armTimer(kIdleTimeout);
        if (m_phase == Phase::Receiving && !m_resumeTimer.isValid())
            m_resumeTimer = m_context.loop.schedule(0, &resumeReading, this);
    }
}

void HttpTransaction::resumeReading(void* context)
{
    auto* self = static_cast<HttpTransaction*>(context);
    self->m_resumeTimer = TimerId();
    if (self->m_phase == Phase::Receiving && !self->m_readPaused)
        self->continueReceiving();
}

void HttpTransaction::armTimer(u32 milliseconds)
{
    m_context.loop.cancel(m_timer);
    m_timer = m_context.loop.schedule(milliseconds, &timerFired, this);
}

void HttpTransaction::touch()
{
    platform::trace::requestProgress(m_traceRequest);
    m_lastActivity = m_context.loop.now();
}

void HttpTransaction::timerFired(void* context)
{
    HttpTransaction* self = static_cast<HttpTransaction*>(context);
    self->m_timer = TimerId();
    if (self->m_phase == Phase::Sending || self->m_phase == Phase::Receiving || self->m_phase == Phase::Streaming) {
        u64 idle = self->m_context.loop.now() - self->m_lastActivity;
        if (idle < kIdleTimeout) {
            self->armTimer(static_cast<u32>(kIdleTimeout - idle));
            return;
        }
    }
    self->finish(NetError::TimedOut);
}

void HttpTransaction::resolved(void* context, ResolveResult& result)
{
    HttpTransaction* self = static_cast<HttpTransaction*>(context);
    self->m_resolveRequest = nullptr;
    platform::trace::event("dns.result", self->m_traceNavigation, "req=%u error=%d addresses=%u", self->m_traceRequest, result.error, static_cast<unsigned>(result.addresses.size()));
    if (result.error != 0 || result.addresses.isEmpty()) {
        self->finish(NetError::NameNotResolved);
        return;
    }
    self->m_phase = Phase::Connecting;
    platform::trace::requestStage(self->m_traceRequest, "tcp");
    self->m_context.loop.cancel(self->m_timer);
    self->m_timer = TimerId();
    self->m_race.start(result.addresses);
}

void HttpTransaction::onConnectWon(platform::TcpSocket& socket)
{
    m_connection->socket() = move(socket);
    if (!m_secure) {
        m_context.pool.connectionEstablished(m_connection);
        m_protocol = HttpProtocol::Http1;
        beginSending();
        return;
    }
    bool allowHttp2 = !m_context.pool.requiresHttp1(key());
    platform::trace::requestStage(m_traceRequest, "tls");
    if (!m_connection->startTls(m_context.tls, StringView(m_host.data(), m_host.size()), key(), allowHttp2)) {
        finishTlsFailure();
        return;
    }
    m_phase = Phase::Handshaking;
    armTimer(kHandshakeTimeout);
    continueHandshake();
}

void HttpTransaction::onConnectFailed(bool timedOut)
{
    finish(timedOut ? NetError::TimedOut : NetError::ConnectionFailed);
}

void HttpTransaction::watchFor(bool read, bool write)
{
    Interest interest = read && write ? Interest::ReadWrite : (read ? Interest::Read : (write ? Interest::Write : Interest::None));
    m_context.loop.watch(m_connection->socket().descriptor(), interest, this);
}

void HttpTransaction::onIoReady(bool, bool, bool)
{
    switch (m_phase) {
    case Phase::Handshaking:
        continueHandshake();
        return;
    case Phase::Sending:
        continueSending();
        return;
    case Phase::Receiving:
        continueReceiving();
        return;
    case Phase::Idle:
    case Phase::Acquiring:
    case Phase::WaitingForSlot:
    case Phase::Resolving:
    case Phase::Connecting:
    case Phase::Streaming:
    case Phase::Finished:
        return;
    }
}

void HttpTransaction::noteTls(HttpConnection* connection)
{
    TlsConnection* tls = connection->tls();
    if (!tls)
        return;
    m_tlsVersion = tls->protocolVersion();
    m_tlsCipherSuite = tls->cipherSuite();
}

void HttpTransaction::continueHandshake()
{
    TlsConnection* tls = m_connection->tls();
    switch (tls->handshake()) {
    case TlsStatus::Done:
        connectionEstablished();
        return;
    case TlsStatus::WantRead:
        watchFor(true, false);
        return;
    case TlsStatus::WantWrite:
        watchFor(false, true);
        return;
    case TlsStatus::Closed:
    case TlsStatus::Failed:
        break;
    }
    finishTlsFailure();
}

void HttpTransaction::finishTlsFailure()
{
    TlsConnection* tls = m_connection->tls();
    if (!tls) {
        finish(NetError::OutOfMemory);
        return;
    }
    fprintf(stderr, "[net] TLS host=%.*s port=%u error=%d verify=0x%08x\n", static_cast<int>(m_host.size()), m_host.data(), static_cast<unsigned>(m_port), tls->lastError(), tls->verificationFlags());
    platform::trace::event("tls.error", m_traceNavigation, "req=%u code=%d verify=0x%08x", m_traceRequest, tls->lastError(), tls->verificationFlags());
    NetError error = NetError::TlsHandshakeFailed;
    switch (tls->failure()) {
    case TlsFailure::Handshake:
        break;
    case TlsFailure::OutOfMemory:
        error = NetError::OutOfMemory;
        break;
    case TlsFailure::CertificateExpired:
        error = NetError::CertificateExpired;
        break;
    case TlsFailure::CertificateNotYetValid:
        error = NetError::CertificateNotYetValid;
        break;
    case TlsFailure::CertificateHostnameMismatch:
        error = NetError::CertificateHostnameMismatch;
        break;
    case TlsFailure::CertificateUntrusted:
        error = NetError::CertificateUntrusted;
        break;
    case TlsFailure::CertificateInvalid:
        error = NetError::CertificateInvalid;
        break;
    }
    finish(error);
}

void HttpTransaction::connectionEstablished()
{
    noteTls(m_connection);
    if (m_connection->tls()->applicationProtocol() != StringView("h2")) {
        m_context.pool.connectionEstablished(m_connection);
        m_protocol = HttpProtocol::Http1;
        beginSending();
        return;
    }
    m_context.loop.unwatch(m_connection->socket().descriptor());
    HttpConnection* connection = m_connection;
    m_connection = nullptr;
    if (!m_context.pool.adoptSession(connection)) {
        finish(NetError::OutOfMemory);
        return;
    }
    attachSession(connection, false);
}

void HttpTransaction::attachSession(HttpConnection* session, bool reused)
{
    platform::trace::event("http.connection", m_traceNavigation, "req=%u protocol=h2 reused=%u", m_traceRequest, reused ? 1u : 0u);
    platform::trace::requestStage(m_traceRequest, "http.wait_headers");
    m_session = session;
    m_reused = reused;
    m_protocol = HttpProtocol::Http2;
    if (m_connectOnly) {
        finish(NetError::None);
        return;
    }
    noteTls(session);
    m_phase = Phase::Streaming;
    touch();
    armTimer(kIdleTimeout);
    if (!submitStream()) {
        m_session = nullptr;
        if (!retry())
            finish(NetError::OutOfMemory);
    }
}

bool HttpTransaction::submitStream()
{
    Vector<char, Pool::Network> names;
    usize extraCount = 0;
    if (m_extraHeaders) {
        for (usize index = 0; index < m_extraHeaders->size(); ++index) {
            StringView name = m_extraHeaders->name(index);
            if (name.isEmpty() || isConnectionSpecific(name) || name.equalsIgnoringAsciiCase("content-length") || !isSafeHeaderText(name) || !isSafeHeaderText(m_extraHeaders->value(index)))
                continue;
            for (char c : name)
                names.push(c >= 'A' && c <= 'Z' ? static_cast<char>(c + 32) : c);
            ++extraCount;
        }
    }
    Http2Header fields[kMaximumHttp2Fields];
    usize count = 0;
    fields[count++] = Http2Header { ":method", StringView(m_method.data(), m_method.size()) };
    fields[count++] = Http2Header { ":scheme", m_secure ? StringView("https") : StringView("http") };
    fields[count++] = Http2Header { ":authority", StringView(m_authority.data(), m_authority.size()) };
    fields[count++] = Http2Header { ":path", StringView(m_target.data(), m_target.size()) };
    fields[count++] = Http2Header { "user-agent", m_userAgent };
    if (!overridesHeader("accept"))
        fields[count++] = Http2Header { "accept", m_accept };
    char contentLength[24];
    if (m_hasBody) {
        int written = snprintf(contentLength, sizeof(contentLength), "%llu", static_cast<unsigned long long>(m_bodyLength));
        fields[count++] = Http2Header { "content-length", StringView(contentLength, static_cast<usize>(written)) };
    }
    if (!m_context.acceptLanguage.isEmpty() && !overridesHeader("accept-language"))
        fields[count++] = Http2Header { "accept-language", m_context.acceptLanguage };
    fields[count++] = Http2Header { "accept-encoding", overridesHeader("range") ? StringView("identity") : acceptEncodingHeader(m_secure, m_allowBrotli) };
    const char urgency[] = { 'u', '=', static_cast<char>('0' + m_urgency) };
    if (m_urgency != kDefaultUrgency && !overridesHeader("priority"))
        fields[count++] = Http2Header { "priority", StringView(urgency, sizeof(urgency)) };
    usize nameOffset = 0;
    if (extraCount) {
        for (usize index = 0; index < m_extraHeaders->size(); ++index) {
            StringView original = m_extraHeaders->name(index);
            if (original.isEmpty() || isConnectionSpecific(original) || original.equalsIgnoringAsciiCase("content-length") || !isSafeHeaderText(original) || !isSafeHeaderText(m_extraHeaders->value(index)))
                continue;
            StringView name(names.data() + nameOffset, original.length());
            nameOffset += original.length();
            StringView value = m_extraHeaders->value(index);
            if (name != StringView("cookie")) {
                if (count == kMaximumHttp2Fields)
                    return false;
                fields[count++] = Http2Header { name, value };
                continue;
            }
            usize start = 0;
            while (start <= value.length()) {
                usize separator = value.find(';', start);
                usize end = separator == StringView::kNotFound ? value.length() : separator;
                StringView crumb = value.substring(start, end - start).trimmedAsciiWhitespace();
                if (!crumb.isEmpty()) {
                    if (count == kMaximumHttp2Fields)
                        return false;
                    fields[count++] = Http2Header { name, crumb };
                }
                if (separator == StringView::kNotFound)
                    break;
                start = separator + 1;
            }
        }
    }
    m_requestStart = platform::monotonicMicroseconds();
    m_streamId = m_session->http2()->submit(fields, count, *this, m_bodyLength ? m_body : nullptr, m_bodyLength);
    return m_streamId > 0;
}

void HttpTransaction::onStreamResponseStart(u16 status)
{
    platform::trace::event("http.response", m_traceNavigation, "req=%u status=%u protocol=h2", m_traceRequest, status);
    platform::trace::requestStage(m_traceRequest, "http.headers");
    m_receivedAny = true;
    touch();
    m_delegate.onResponseStart(status, StringView());
}

void HttpTransaction::onStreamHeader(StringView name, StringView value)
{
    m_delegate.onResponseHeader(name, value);
}

void HttpTransaction::onStreamHeadersComplete()
{
    m_delegate.onResponseHeadersComplete();
}

void HttpTransaction::onStreamData(const u8* data, usize length)
{
    touch();
    m_delegate.onResponseData(data, length);
}

void HttpTransaction::onStreamBodySent(usize length)
{
    reportBodySent(m_bodySent + length);
}

void HttpTransaction::reportBodySent(usize total)
{
    m_bodySent = total;
    m_delegate.onBodySent(total);
}

void HttpTransaction::onStreamClosed(StreamEnd end)
{
    m_streamId = 0;
    switch (end) {
    case StreamEnd::Complete:
        finish(NetError::None);
        return;
    case StreamEnd::Http11Required:
        m_context.pool.requireHttp1(key());
        if (!m_receivedAny && retry())
            return;
        finish(NetError::ProtocolError);
        return;
    case StreamEnd::Refused:
        if (!m_receivedAny && retry())
            return;
        finish(NetError::ConnectionFailed);
        return;
    case StreamEnd::ConnectionLost:
        if (m_reused && !m_receivedAny && retry())
            return;
        finish(m_receivedAny ? NetError::ConnectionClosed : NetError::ConnectionFailed);
        return;
    case StreamEnd::ProtocolError:
        finish(NetError::ProtocolError);
        return;
    }
}

void HttpTransaction::beginSending()
{
    if (m_connectOnly) {
        m_reusableOnComplete = true;
        finish(NetError::None);
        return;
    }
    platform::trace::event("http.connection", m_traceNavigation, "req=%u protocol=http1 reused=%u", m_traceRequest, m_reused ? 1u : 0u);
    platform::trace::requestStage(m_traceRequest, "http.send");
    buildHttp1Request();
    m_requestStart = platform::monotonicMicroseconds();
    m_phase = Phase::Sending;
    touch();
    armTimer(kIdleTimeout);
    continueSending();
}

bool HttpTransaction::retry()
{
    if (m_retries >= kMaximumRetries)
        return false;
    ++m_retries;
    platform::trace::event("http.retry", m_traceNavigation, "req=%u attempt=%u", m_traceRequest, m_retries);
    detachStream();
    dropConnection();
    m_reused = false;
    m_receivedAny = false;
    m_requestSent = 0;
    m_bodySent = 0;
    m_parser.reset(m_head);
    m_phase = Phase::Acquiring;
    scheduleAcquire();
    return true;
}

void HttpTransaction::continueSending()
{
    while (m_requestSent < m_request.size() || m_bodySent < m_bodyLength) {
        bool head = m_requestSent < m_request.size();
        const u8* data = head ? reinterpret_cast<const u8*>(m_request.data()) + m_requestSent : m_body + m_bodySent;
        usize length = head ? m_request.size() - m_requestSent : m_bodyLength - m_bodySent;
        bool wantRead;
        platform::IoResult result = m_connection->write(data, length, wantRead);
        if (result.status == platform::IoStatus::Done) {
            if (head)
                m_requestSent += result.bytes;
            else
                reportBodySent(m_bodySent + result.bytes);
            touch();
            continue;
        }
        if (result.status == platform::IoStatus::WouldBlock) {
            watchFor(wantRead, !wantRead);
            return;
        }
        if (!m_reused || !retry())
            finish(NetError::ConnectionClosed);
        return;
    }
    m_phase = Phase::Receiving;
    platform::trace::requestStage(m_traceRequest, "http.wait_headers");
    if (!m_readBuffer) {
        m_readBuffer = static_cast<u8*>(memory::tryAllocate(Pool::Network, kReadBufferSize));
        if (!m_readBuffer) {
            finish(NetError::OutOfMemory);
            return;
        }
    }
    watchFor(true, false);
    continueReceiving();
}

void HttpTransaction::continueReceiving()
{
    while (m_phase == Phase::Receiving && !m_readPaused) {
        bool wantWrite;
        platform::IoResult result = m_connection->read(m_readBuffer, kReadBufferSize, wantWrite);
        if (result.status == platform::IoStatus::Done) {
            if (!m_receivedAny)
                platform::trace::requestStage(m_traceRequest, "http.headers");
            m_receivedAny = true;
            touch();
            usize consumed = 0;
            m_feeding = true;
            Http1ResponseParser::Result parsed = m_parser.feed(m_readBuffer, result.bytes, consumed);
            m_feeding = false;
            if (m_phase != Phase::Receiving) {
                releaseReadBuffer();
                return;
            }
            if (parsed == Http1ResponseParser::Result::Complete) {
                TlsConnection* tls = m_connection->tls();
                m_reusableOnComplete = m_parser.isKeepAlive() && consumed == result.bytes && (!tls || tls->bufferedBytes() == 0);
                finish(NetError::None);
                return;
            }
            if (parsed == Http1ResponseParser::Result::Failed) {
                const StringView method(m_method.data(), m_method.size());
                if (m_reused && !m_parser.hasStatus() && (method == "GET" || method == "HEAD") && retry())
                    return;
                finish(NetError::ProtocolError);
                return;
            }
            continue;
        }
        if (result.status == platform::IoStatus::WouldBlock) {
            watchFor(!wantWrite, wantWrite);
            return;
        }
        if (m_reused && !m_receivedAny && retry())
            return;
        if (result.status == platform::IoStatus::Closed) {
            Http1ResponseParser::Result parsed = m_parser.finishAtEof(!m_secure);
            finish(parsed == Http1ResponseParser::Result::Complete ? NetError::None : NetError::ConnectionClosed);
            return;
        }
        finish(NetError::ConnectionClosed);
        return;
    }
}

void HttpTransaction::releaseReadBuffer()
{
    if (!m_readBuffer)
        return;
    memory::deallocate(Pool::Network, m_readBuffer, kReadBufferSize);
    m_readBuffer = nullptr;
}

void HttpTransaction::detachStream()
{
    if (m_session && m_streamId > 0)
        m_session->http2()->cancel(m_streamId);
    m_streamId = 0;
    m_session = nullptr;
}

void HttpTransaction::dropConnection()
{
    if (!m_connection)
        return;
    if (m_connection->socket().isOpen())
        m_context.loop.unwatch(m_connection->socket().descriptor());
    m_context.pool.destroyConnection(m_connection);
    m_connection = nullptr;
}

void HttpTransaction::finish(NetError error)
{
    if (m_phase == Phase::Finished || m_phase == Phase::Idle)
        return;
    platform::trace::event("http.end", m_traceNavigation, "req=%u result=%s retries=%u protocol=%s reused=%u", m_traceRequest, describeNetError(error), m_retries, m_protocol == HttpProtocol::Http2 ? "h2" : m_protocol == HttpProtocol::Http1 ? "http1" : "none", m_reused ? 1u : 0u);
    bool reusable = error == NetError::None && m_reusableOnComplete;
    m_reusableOnComplete = false;
    if (m_phase == Phase::WaitingForSlot)
        m_context.pool.cancelWait(this);
    m_race.cancel();
    m_phase = Phase::Finished;
    if (m_resolveRequest) {
        m_context.resolver.cancel(m_resolveRequest);
        m_resolveRequest = nullptr;
    }
    m_context.loop.cancel(m_timer);
    m_timer = TimerId();
    m_context.loop.cancel(m_resumeTimer);
    m_resumeTimer = TimerId();
    if (error == NetError::None) {
        if (m_connection)
            m_connection->saveTlsSession();
        else if (m_session)
            m_session->saveTlsSession();
    }
    detachStream();
    if (m_connection) {
        if (reusable) {
            m_context.loop.unwatch(m_connection->socket().descriptor());
            m_context.pool.release(m_connection);
            m_connection = nullptr;
        } else {
            dropConnection();
        }
    }
    m_parser.abort();
    if (!m_feeding)
        releaseReadBuffer();
    m_delegate.onTransactionComplete(error);
}

}
