#include "net/network_thread.h"

#include "base/memory.h"
#include "base/ref.h"
#include "net/hsts.h"
#include "platform/clock.h"

namespace mh::net {

namespace {

constexpr usize kNetworkThreadStack = 1u << 20;

void appendBytes(Vector<u8, Pool::Network>& output, StringView text)
{
    if (!text.isEmpty())
        output.append(reinterpret_cast<const u8*>(text.data()), text.length());
}

StringView bytesView(const Vector<u8, Pool::Network>& bytes, usize begin, usize end)
{
    return StringView(reinterpret_cast<const char*>(bytes.data()) + begin, end - begin);
}

}

struct NetworkThread::Job {
    explicit Job(NetworkThread& owner)
        : thread(owner)
    {
    }

    virtual ~Job() = default;

    virtual void stopIo() = 0;
    virtual void destroyIo() = 0;
    virtual void dispose() = 0;

    void retain() { ++refCount; }

    void release()
    {
        if (--refCount == 0)
            dispose();
    }

    void postDeliveryLocked(Task deliver)
    {
        if (!destination || deliveryPosted)
            return;
        deliveryPosted = true;
        retain();
        destination->post(deliver, this, delivery);
    }

    void requestDelivery(Task deliver)
    {
        platform::MutexLocker locker(mutex);
        postDeliveryLocked(deliver);
    }

    void unbind()
    {
        platform::MutexLocker locker(mutex);
        destination = nullptr;
    }

    AtomicRefCount refCount { 1 };
    NetworkThread& thread;
    platform::Mutex mutex;
    EventLoop* destination { nullptr };
    Delivery delivery { Delivery::BetweenScripts };
    bool deliveryPosted { false };
    Job* previous { nullptr };
    Job* next { nullptr };
    bool live { false };
    bool cancelled { false };
};

struct NetworkThread::Exchange final : public NetworkThread::Job, public HttpClientDelegate {
    enum class Kind : u8 {
        ResponseStart,
        Header,
        HeadersComplete,
        Data,
        Complete,
    };

    struct Event {
        Kind kind { Kind::Data };
        u16 status { 0 };
        NetError error { NetError::None };
        HttpProtocol protocol { HttpProtocol::None };
        bool reused { false };
        u64 requestStart { 0 };
        usize split { 0 };
        Vector<u8, Pool::Network> bytes;
    };

    using Job::Job;

    void stopIo() override { transaction->cancel(); }

    void destroyIo() override
    {
        destroyAt(transaction);
        memory::deallocate(Pool::Network, transaction, sizeof(HttpTransaction));
        transaction = nullptr;
    }

    void dispose() override
    {
        destroyAt(this);
        memory::deallocate(Pool::Network, this, sizeof(Exchange));
    }

    Event event(Kind kind) const
    {
        Event result;
        result.kind = kind;
        if (transaction) {
            result.protocol = transaction->protocol();
            result.reused = transaction->wasReused();
            result.requestStart = transaction->requestStart();
        }
        return result;
    }

    void enqueue(Event&& item)
    {
        bool throttle = false;
        {
            platform::MutexLocker locker(mutex);
            if (!destination)
                return;
            if (item.kind == Kind::Data) {
                queuedBytes += item.bytes.size();
                if (queuedBytes > NetworkTransaction::kMaximumQueuedBytes && !throttled) {
                    throttled = true;
                    throttle = true;
                }
            }
            inbox.push(move(item));
            postDeliveryLocked(&NetworkTransaction::deliverPosted);
        }
        if (throttle)
            applyPause();
    }

    void applyPause()
    {
        if (!transaction || cancelled)
            return;
        bool paused;
        {
            platform::MutexLocker locker(mutex);
            paused = ownerPaused || throttled;
        }
        transaction->setReadPaused(paused);
    }

    void onBodySent(usize bytes) override { __atomic_store_n(&uploaded, bytes, __ATOMIC_RELAXED); }

    void onResponseStart(u16 status, StringView reason) override
    {
        if (cancelled)
            return;
        Event item = event(Kind::ResponseStart);
        item.status = status;
        appendBytes(item.bytes, reason);
        enqueue(move(item));
    }

    void onResponseHeader(StringView name, StringView value) override
    {
        if (cancelled)
            return;
        Event item = event(Kind::Header);
        item.split = name.length();
        item.bytes.reserve(name.length() + value.length());
        appendBytes(item.bytes, name);
        appendBytes(item.bytes, value);
        enqueue(move(item));
    }

    void onResponseHeadersComplete() override
    {
        if (!cancelled)
            enqueue(event(Kind::HeadersComplete));
    }

    void onResponseData(const u8* data, usize length) override
    {
        if (cancelled || !length)
            return;
        Event item = event(Kind::Data);
        item.bytes.append(data, length);
        enqueue(move(item));
    }

    void onTransactionComplete(NetError error) override
    {
        if (cancelled)
            return;
        Event item = event(Kind::Complete);
        item.error = error;
        enqueue(move(item));
        thread.post(&NetworkThread::retireJob, this);
    }

    Url url;
    HttpMethod method { HttpMethod::Get };
    Vector<char, Pool::Network> methodName;
    HeaderList headers;
    Vector<char, Pool::Network> accept;
    Vector<char, Pool::Network> userAgent;
    Vector<u8, Pool::Network> body;
    bool hasHeaders { false };
    bool hasBodyBytes { false };
    bool hasBody { false };
    bool allowBrotli { true };
    u8 urgency { kDefaultUrgency };
    u32 traceRequest { 0 };

    Vector<Event, Pool::Network> inbox;
    usize queuedBytes { 0 };
    bool ownerPaused { false };
    bool throttled { false };
    bool resumePosted { false };

    HttpTransaction* transaction { nullptr };
    usize uploaded { 0 };

    NetworkTransaction* client { nullptr };
    Vector<Event, Pool::Network> pending;
    usize pendingIndex { 0 };
};

struct NetworkThread::Channel final : public NetworkThread::Job, public WebSocketDelegate {
    enum class Kind : u8 {
        Open,
        Message,
        Error,
        Close,
        Drained,
        Cookie,
    };

    struct Event {
        Kind kind { Kind::Message };
        bool flag { false };
        u16 code { 0 };
        usize amount { 0 };
        Vector<u8, Pool::Network> bytes;
    };

    struct Command {
        bool close { false };
        bool binary { false };
        u16 code { 0 };
        Vector<u8, Pool::Network> bytes;
    };

    using Job::Job;

    void stopIo() override { client->abort(); }

    void destroyIo() override
    {
        destroyAt(client);
        memory::deallocate(Pool::Network, client, sizeof(WebSocketClient));
        client = nullptr;
    }

    void dispose() override
    {
        destroyAt(this);
        memory::deallocate(Pool::Network, this, sizeof(Channel));
    }

    void enqueue(Event&& item)
    {
        platform::MutexLocker locker(mutex);
        if (!destination)
            return;
        inbox.push(move(item));
        postDeliveryLocked(&NetworkWebSocket::deliverPosted);
    }

    void command(Command&& item)
    {
        bool post = false;
        {
            platform::MutexLocker locker(mutex);
            outbox.push(move(item));
            if (!flushPosted) {
                flushPosted = true;
                post = true;
            }
        }
        if (post)
            thread.post(&NetworkThread::flushChannel, this);
    }

    void onWebSocketOpen(StringView protocol, StringView extensions) override
    {
        if (cancelled)
            return;
        Event item;
        item.kind = Kind::Open;
        item.amount = protocol.length();
        appendBytes(item.bytes, protocol);
        appendBytes(item.bytes, extensions);
        enqueue(move(item));
    }

    void onWebSocketMessage(const u8* data, usize length, bool isBinary) override
    {
        if (cancelled)
            return;
        Event item;
        item.kind = Kind::Message;
        item.flag = isBinary;
        if (length)
            item.bytes.append(data, length);
        enqueue(move(item));
    }

    void onWebSocketError() override
    {
        if (cancelled)
            return;
        Event item;
        item.kind = Kind::Error;
        enqueue(move(item));
    }

    void onWebSocketClose(u16 code, StringView reason, bool wasClean) override
    {
        if (cancelled)
            return;
        Event item;
        item.kind = Kind::Close;
        item.code = code;
        item.flag = wasClean;
        appendBytes(item.bytes, reason);
        enqueue(move(item));
        thread.post(&NetworkThread::retireJob, this);
    }

    void onWebSocketDrained(usize bytes) override
    {
        if (cancelled)
            return;
        Event item;
        item.kind = Kind::Drained;
        item.amount = bytes;
        enqueue(move(item));
    }

    void onWebSocketCookie(StringView value) override
    {
        if (cancelled)
            return;
        Event item;
        item.kind = Kind::Cookie;
        appendBytes(item.bytes, value);
        enqueue(move(item));
    }

    Url url;
    Vector<char, Pool::Network> origin;
    Vector<char, Pool::Network> protocols;
    Vector<char, Pool::Network> cookies;
    Vector<char, Pool::Network> userAgent;

    Vector<Event, Pool::Network> inbox;
    Vector<Command, Pool::Network> outbox;
    bool flushPosted { false };

    WebSocketClient* client { nullptr };

    NetworkWebSocket* socket { nullptr };
    Vector<Event, Pool::Network> pending;
    usize pendingIndex { 0 };
};

struct NetworkThread::Warmup final : public NetworkThread::Job, public HttpClientDelegate {
    using Job::Job;

    void stopIo() override
    {
        if (transaction)
            transaction->cancel();
        if (lookup)
            thread.m_context.resolver.cancel(lookup);
        lookup = nullptr;
        for (usize index = 0; index < thread.m_lookups.size(); ++index) {
            if (thread.m_lookups[index] == this) {
                thread.m_lookups.remove(index);
                break;
            }
        }
    }

    void destroyIo() override
    {
        if (!transaction)
            return;
        destroyAt(transaction);
        memory::deallocate(Pool::Network, transaction, sizeof(HttpTransaction));
        transaction = nullptr;
    }

    void dispose() override
    {
        destroyAt(this);
        memory::deallocate(Pool::Network, this, sizeof(Warmup));
    }

    static void resolved(void* opaque, ResolveResult&)
    {
        auto* warmup = static_cast<Warmup*>(opaque);
        NetworkThread& thread = warmup->thread;
        warmup->lookup = nullptr;
        thread.m_lookups.remove(0);
        thread.retire(warmup);
        thread.resolveNext();
    }

    void onResponseStart(u16, StringView) override { }
    void onResponseHeader(StringView, StringView) override { }
    void onResponseHeadersComplete() override { }
    void onResponseData(const u8*, usize) override { }

    void onTransactionComplete(NetError) override
    {
        if (!cancelled)
            thread.post(&NetworkThread::retireJob, this);
    }

    Url url;
    ConnectionHint hint { ConnectionHint::Resolve };
    HttpTransaction* transaction { nullptr };
    Resolver::Request* lookup { nullptr };
};

NetworkThread::NetworkThread(Resolver& resolver, TlsClientConfig& tls)
    : m_pool(m_loop)
    , m_context { m_loop, resolver, tls, m_pool, StringView(), StringView() }
{
}

NetworkThread::~NetworkThread()
{
    stop();
    if (m_initialized)
        m_loop.runOnce(0);
}

bool NetworkThread::start(StringView userAgent, StringView acceptLanguage)
{
    if (m_running)
        return true;
    if (!m_initialized) {
        if (!m_loop.initialize())
            return false;
        m_initialized = true;
    }
    m_context.userAgent = userAgent;
    m_context.acceptLanguage = acceptLanguage;
    m_closing = false;
    m_running = m_thread.start(&threadMain, this, kNetworkThreadStack, "matterhorn.net");
    return m_running;
}

void NetworkThread::stop()
{
    if (!m_running)
        return;
    m_loop.post(&shutdown, this);
    m_thread.join();
    m_running = false;
}

void NetworkThread::closeConnections()
{
    if (m_running)
        m_loop.post(&closeAll, this);
}

void NetworkThread::threadMain(void* opaque)
{
    auto& thread = *static_cast<NetworkThread*>(opaque);
    thread.m_loop.run();
    thread.m_loop.runOnce(0);
}

void NetworkThread::shutdown(void* opaque)
{
    auto& thread = *static_cast<NetworkThread*>(opaque);
    thread.m_closing = true;
    while (thread.m_live)
        thread.cancel(thread.m_live);
    thread.m_pool.closeAll();
    thread.m_loop.stop();
}

void NetworkThread::closeAll(void* opaque)
{
    static_cast<NetworkThread*>(opaque)->m_pool.closeAll();
}

void NetworkThread::post(Task task, Job* job)
{
    job->retain();
    m_loop.post(task, job);
}

void NetworkThread::attach(Job* job)
{
    job->retain();
    job->live = true;
    job->next = m_live;
    if (m_live)
        m_live->previous = job;
    m_live = job;
}

void NetworkThread::cancel(Job* job)
{
    if (!job->live)
        return;
    job->cancelled = true;
    job->stopIo();
    retire(job);
}

void NetworkThread::retire(Job* job)
{
    if (!job->live)
        return;
    job->live = false;
    if (job->previous)
        job->previous->next = job->next;
    else
        m_live = job->next;
    if (job->next)
        job->next->previous = job->previous;
    job->previous = nullptr;
    job->next = nullptr;
    job->destroyIo();
    job->release();
}

void NetworkThread::cancelJob(void* opaque)
{
    auto* job = static_cast<Job*>(opaque);
    job->thread.cancel(job);
    job->release();
}

void NetworkThread::retireJob(void* opaque)
{
    auto* job = static_cast<Job*>(opaque);
    job->thread.retire(job);
    job->release();
}

void NetworkThread::startExchange(void* opaque)
{
    auto* exchange = static_cast<Exchange*>(static_cast<Job*>(opaque));
    NetworkThread& thread = exchange->thread;
    bool detached;
    {
        platform::MutexLocker locker(exchange->mutex);
        detached = !exchange->destination;
    }
    void* storage = detached ? nullptr : memory::tryAllocate(Pool::Network, sizeof(HttpTransaction));
    if (!storage) {
        if (!detached) {
            Exchange::Event item = exchange->event(Exchange::Kind::Complete);
            item.error = NetError::OutOfMemory;
            exchange->enqueue(move(item));
        }
        exchange->release();
        return;
    }
    exchange->transaction = constructAt<HttpTransaction>(storage, thread.m_context, *exchange);
    thread.attach(exchange);
    HttpRequestOptions options;
    options.headers = exchange->hasHeaders ? &exchange->headers : nullptr;
    options.methodName = StringView(exchange->methodName.data(), exchange->methodName.size());
    options.accept = StringView(exchange->accept.data(), exchange->accept.size());
    options.userAgent = StringView(exchange->userAgent.data(), exchange->userAgent.size());
    options.body = exchange->hasBodyBytes ? exchange->body.data() : nullptr;
    options.bodyLength = exchange->body.size();
    options.hasBody = exchange->hasBody;
    options.allowBrotli = exchange->allowBrotli;
    options.urgency = exchange->urgency;
    options.traceRequest = exchange->traceRequest;
    if (exchange->transaction->start(exchange->url, exchange->method, options)) {
        exchange->applyPause();
    } else {
        Exchange::Event item = exchange->event(Exchange::Kind::Complete);
        item.error = NetError::InvalidUrl;
        exchange->enqueue(move(item));
        thread.retire(exchange);
    }
    exchange->release();
}

void NetworkThread::prepareConnection(const Url& url, ConnectionHint hint)
{
    if (!m_running || !HttpTransaction::supports(url))
        return;
    void* storage = memory::tryAllocate(Pool::Network, sizeof(Warmup));
    if (!storage)
        return;
    auto* warmup = constructAt<Warmup>(storage, *this);
    warmup->url = url.clone();
    warmup->hint = hint;
    post(&startWarmup, warmup);
    warmup->release();
}

void NetworkThread::startWarmup(void* opaque)
{
    auto* warmup = static_cast<Warmup*>(static_cast<Job*>(opaque));
    NetworkThread& thread = warmup->thread;
    if (thread.m_closing) {
        warmup->release();
        return;
    }
    if (warmup->hint == ConnectionHint::Resolve) {
        if (thread.m_lookups.size() < kMaximumLookups) {
            thread.attach(warmup);
            thread.m_lookups.push(warmup);
            if (thread.m_lookups.size() == 1)
                thread.resolveNext();
        }
    } else if (void* storage = memory::tryAllocate(Pool::Network, sizeof(HttpTransaction))) {
        warmup->transaction = constructAt<HttpTransaction>(storage, thread.m_context, *warmup);
        thread.attach(warmup);
        HttpRequestOptions options;
        options.connectOnly = true;
        if (!warmup->transaction->start(warmup->url, HttpMethod::Get, options))
            thread.retire(warmup);
    }
    warmup->release();
}

void NetworkThread::resolveNext()
{
    while (!m_lookups.isEmpty()) {
        Warmup* warmup = m_lookups[0];
        StringView host = warmup->url.hostname();
        if (warmup->url.hostKind() == HostKind::Domain)
            warmup->lookup = m_context.resolver.resolve(host, static_cast<u16>(warmup->url.effectivePort()), m_loop, &Warmup::resolved, warmup);
        if (warmup->lookup)
            return;
        m_lookups.remove(0);
        retire(warmup);
    }
}

void NetworkThread::pauseExchange(void* opaque)
{
    auto* exchange = static_cast<Exchange*>(static_cast<Job*>(opaque));
    exchange->applyPause();
    exchange->release();
}

void NetworkThread::resumeExchange(void* opaque)
{
    auto* exchange = static_cast<Exchange*>(static_cast<Job*>(opaque));
    {
        platform::MutexLocker locker(exchange->mutex);
        exchange->throttled = false;
        exchange->resumePosted = false;
    }
    exchange->applyPause();
    exchange->release();
}

void NetworkThread::connectChannel(void* opaque)
{
    auto* channel = static_cast<Channel*>(static_cast<Job*>(opaque));
    NetworkThread& thread = channel->thread;
    bool detached;
    {
        platform::MutexLocker locker(channel->mutex);
        detached = !channel->destination;
    }
    void* storage = detached ? nullptr : memory::tryAllocate(Pool::Network, sizeof(WebSocketClient));
    if (!storage) {
        if (!detached) {
            channel->onWebSocketError();
            channel->onWebSocketClose(1006, StringView(), false);
        }
        channel->release();
        return;
    }
    channel->client = constructAt<WebSocketClient>(storage, thread.m_context, *channel);
    thread.attach(channel);
    if (!channel->client->connect(channel->url, StringView(channel->origin.data(), channel->origin.size()),
            StringView(channel->protocols.data(), channel->protocols.size()), StringView(channel->cookies.data(), channel->cookies.size()),
            StringView(channel->userAgent.data(), channel->userAgent.size()))) {
        channel->onWebSocketError();
        channel->onWebSocketClose(1006, StringView(), false);
    }
    channel->release();
}

void NetworkThread::flushChannel(void* opaque)
{
    auto* channel = static_cast<Channel*>(static_cast<Job*>(opaque));
    Vector<Channel::Command, Pool::Network> commands;
    {
        platform::MutexLocker locker(channel->mutex);
        channel->flushPosted = false;
        commands = move(channel->outbox);
    }
    for (Channel::Command& item : commands) {
        if (!channel->client || channel->cancelled)
            break;
        if (item.close)
            channel->client->close(item.code, bytesView(item.bytes, 0, item.bytes.size()));
        else
            channel->client->send(item.bytes.data(), item.bytes.size(), item.binary);
    }
    channel->release();
}

NetworkTransaction::NetworkTransaction(NetworkContext& context, HttpClientDelegate& delegate)
    : m_context(context)
    , m_delegate(delegate)
{
}

NetworkTransaction::~NetworkTransaction()
{
    detach(true);
}

bool NetworkTransaction::start(const Url& url, HttpMethod method, const HttpRequestOptions& options)
{
    MH_CHECK(!m_active);
    MH_CHECK(m_context.transport);
    if (!HttpTransaction::supports(url))
        return false;
    detach(true);
    void* storage = memory::tryAllocate(Pool::Network, sizeof(NetworkThread::Exchange));
    if (!storage)
        return false;
    auto* exchange = constructAt<NetworkThread::Exchange>(storage, *m_context.transport);
    exchange->url = url.clone();
    exchange->method = method;
    if (!options.methodName.isEmpty())
        exchange->methodName.append(options.methodName.data(), options.methodName.length());
    if (options.headers) {
        exchange->hasHeaders = true;
        for (usize index = 0; index < options.headers->size(); ++index)
            exchange->headers.add(options.headers->name(index), options.headers->value(index));
    }
    if (!options.accept.isEmpty())
        exchange->accept.append(options.accept.data(), options.accept.length());
    exchange->userAgent.append(options.userAgent.data(), options.userAgent.length());
    if (options.body) {
        exchange->hasBodyBytes = true;
        if (options.bodyLength)
            exchange->body.append(options.body, options.bodyLength);
    }
    exchange->hasBody = options.hasBody;
    exchange->allowBrotli = options.allowBrotli;
    exchange->urgency = options.urgency;
    exchange->traceRequest = options.traceRequest;
    exchange->delivery = options.delivery;
    exchange->destination = &m_context.loop;
    exchange->client = this;
    m_exchange = exchange;
    m_active = true;
    m_readPaused = false;
    m_reused = false;
    m_protocol = HttpProtocol::None;
    m_requestStart = 0;
    m_context.transport->post(&NetworkThread::startExchange, exchange);
    return true;
}

void NetworkTransaction::cancel()
{
    if (!m_active)
        return;
    m_active = false;
    detach(true);
    m_delegate.onTransactionComplete(NetError::Aborted);
}

void NetworkTransaction::setReadPaused(bool paused)
{
    if (!m_active || m_readPaused == paused)
        return;
    m_readPaused = paused;
    {
        platform::MutexLocker locker(m_exchange->mutex);
        m_exchange->ownerPaused = paused;
    }
    m_exchange->thread.post(&NetworkThread::pauseExchange, m_exchange);
    if (!paused)
        m_exchange->requestDelivery(&deliverPosted);
}

void NetworkTransaction::setHeld(bool held)
{
    if (m_held == held)
        return;
    m_held = held;
    if (!held && m_active)
        m_exchange->requestDelivery(&deliverPosted);
}

void NetworkTransaction::drop()
{
    m_active = false;
    detach(true);
}

usize NetworkTransaction::uploadedBytes() const
{
    return m_exchange ? __atomic_load_n(&m_exchange->uploaded, __ATOMIC_RELAXED) : 0;
}

void NetworkTransaction::detach(bool cancelRemote)
{
    NetworkThread::Exchange* exchange = m_exchange;
    if (!exchange)
        return;
    m_exchange = nullptr;
    exchange->unbind();
    exchange->client = nullptr;
    exchange->pending.clear();
    exchange->pendingIndex = 0;
    if (cancelRemote)
        exchange->thread.post(&NetworkThread::cancelJob, exchange);
    exchange->release();
}

void NetworkTransaction::deliverPosted(void* opaque)
{
    auto* exchange = static_cast<NetworkThread::Exchange*>(static_cast<NetworkThread::Job*>(opaque));
    {
        platform::MutexLocker locker(exchange->mutex);
        exchange->deliveryPosted = false;
        for (NetworkThread::Exchange::Event& item : exchange->inbox)
            exchange->pending.push(move(item));
        exchange->inbox.clear();
    }
    if (exchange->client) {
        exchange->client->deliver();
    } else {
        exchange->pending.clear();
        exchange->pendingIndex = 0;
    }
    exchange->release();
}

void NetworkTransaction::deliver()
{
    using Kind = NetworkThread::Exchange::Kind;
    NetworkThread::Exchange* exchange = m_exchange;
    NetworkTransaction* self = this;
    exchange->retain();
    usize consumed = 0;
    while (exchange->client == self && !self->m_readPaused && !self->m_held && exchange->pendingIndex < exchange->pending.size()) {
        NetworkThread::Exchange::Event item = move(exchange->pending[exchange->pendingIndex++]);
        if (item.kind != Kind::Header && item.kind != Kind::Data) {
            m_protocol = item.protocol;
            m_reused = item.reused;
        }
        switch (item.kind) {
        case Kind::ResponseStart:
            m_requestStart = item.requestStart;
            m_delegate.onResponseStart(item.status, bytesView(item.bytes, 0, item.bytes.size()));
            break;
        case Kind::Header:
            m_delegate.onResponseHeader(bytesView(item.bytes, 0, item.split), bytesView(item.bytes, item.split, item.bytes.size()));
            break;
        case Kind::HeadersComplete:
            m_delegate.onResponseHeadersComplete();
            break;
        case Kind::Data:
            consumed += item.bytes.size();
            m_delegate.onResponseData(item.bytes.data(), item.bytes.size());
            break;
        case Kind::Complete:
            m_active = false;
            detach(false);
            m_delegate.onTransactionComplete(item.error);
            break;
        }
    }
    if (exchange->pendingIndex == exchange->pending.size()) {
        exchange->pending.clear();
        exchange->pendingIndex = 0;
    }
    if (consumed) {
        bool resume = false;
        {
            platform::MutexLocker locker(exchange->mutex);
            exchange->queuedBytes -= consumed;
            if (exchange->throttled && !exchange->resumePosted && exchange->destination
                && exchange->queuedBytes <= kMaximumQueuedBytes / 2) {
                exchange->resumePosted = true;
                resume = true;
            }
        }
        if (resume)
            exchange->thread.post(&NetworkThread::resumeExchange, exchange);
    }
    exchange->release();
}

NetworkWebSocket::NetworkWebSocket(NetworkContext& network, WebSocketDelegate& delegate)
    : m_network(network)
    , m_delegate(delegate)
{
}

NetworkWebSocket::~NetworkWebSocket()
{
    m_network.loop.cancel(m_dropTimer);
    detach(true);
}

bool NetworkWebSocket::connect(const Url& url, StringView origin, StringView protocols, const Url& topLevel, bool crossSite, LoadGroup* group)
{
    MH_CHECK(m_network.transport);
    if (m_phase != Phase::Idle || !WebSocketClient::supports(url))
        return false;
    m_url = url.clone();
    const i64 now = platform::wallClockSeconds();
    if (m_network.hsts && m_url.scheme() == "ws" && m_url.hostKind() == HostKind::Domain && m_network.hsts->shouldUpgrade(m_url.hostname(), now))
        m_url.set(UrlPart::Protocol, "wss");
    if (m_network.filter && !m_network.filter->allowsRequest(m_url, topLevel, RequestDestination::Empty))
        return false;
    void* storage = memory::tryAllocate(Pool::Network, sizeof(NetworkThread::Channel));
    if (!storage)
        return false;
    auto* channel = constructAt<NetworkThread::Channel>(storage, *m_network.transport);
    channel->url = m_url.clone();
    m_cookieContext = cookieContextFor(m_url, topLevel, crossSite);
    if (m_network.cookies)
        m_network.cookies->buildCookieHeader(m_url, m_cookieContext, now, channel->cookies);
    if (!origin.isEmpty())
        channel->origin.append(origin.data(), origin.length());
    if (!protocols.isEmpty())
        channel->protocols.append(protocols.data(), protocols.length());
    channel->destination = &m_network.loop;
    channel->socket = this;
    m_channel = channel;
    m_phase = Phase::Connecting;
    joinGroup(group);
    channel->userAgent.append(groupUserAgent().data(), groupUserAgent().length());
    m_network.transport->post(&NetworkThread::connectChannel, channel);
    return true;
}

bool NetworkWebSocket::send(const u8* data, usize length, bool isBinary)
{
    if (m_phase != Phase::Open)
        return false;
    if (length > WebSocketClient::kMaxFramePayload) {
        fail();
        return false;
    }
    NetworkThread::Channel::Command item;
    item.binary = isBinary;
    if (length)
        item.bytes.append(data, length);
    m_buffered += length;
    m_channel->command(move(item));
    return true;
}

void NetworkWebSocket::close(u16 code, StringView reason)
{
    if (m_phase == Phase::Idle || m_phase == Phase::Closing || m_phase == Phase::Closed)
        return;
    if (m_phase == Phase::Connecting) {
        fail();
        return;
    }
    m_phase = Phase::Closing;
    NetworkThread::Channel::Command item;
    item.close = true;
    item.code = code;
    appendBytes(item.bytes, reason);
    m_channel->command(move(item));
}

void NetworkWebSocket::abort()
{
    leaveGroup();
    m_network.loop.cancel(m_dropTimer);
    m_dropTimer = {};
    detach(true);
    if (m_phase != Phase::Idle)
        m_phase = Phase::Closed;
}

void NetworkWebSocket::fail()
{
    detach(true);
    m_phase = Phase::Closed;
    m_delegate.onWebSocketError();
    m_delegate.onWebSocketClose(1006, StringView(), false);
}

void NetworkWebSocket::groupReleased()
{
    if (m_dropped) {
        m_dropped = false;
        m_dropTimer = m_network.loop.schedule(0, &reportDropped, this);
    } else if (m_channel) {
        m_channel->requestDelivery(&deliverPosted);
    }
}

void NetworkWebSocket::dropConnection()
{
    if (m_phase != Phase::Connecting && m_phase != Phase::Open && m_phase != Phase::Closing)
        return;
    detach(true);
    m_phase = Phase::Closed;
    m_dropped = true;
}

void NetworkWebSocket::reportDropped(void* opaque)
{
    auto* socket = static_cast<NetworkWebSocket*>(opaque);
    socket->m_dropTimer = {};
    socket->fail();
}

void NetworkWebSocket::detach(bool abortRemote)
{
    NetworkThread::Channel* channel = m_channel;
    if (!channel)
        return;
    m_channel = nullptr;
    channel->unbind();
    channel->socket = nullptr;
    channel->pending.clear();
    channel->pendingIndex = 0;
    if (abortRemote)
        channel->thread.post(&NetworkThread::cancelJob, channel);
    channel->release();
}

void NetworkWebSocket::deliverPosted(void* opaque)
{
    auto* channel = static_cast<NetworkThread::Channel*>(static_cast<NetworkThread::Job*>(opaque));
    {
        platform::MutexLocker locker(channel->mutex);
        channel->deliveryPosted = false;
        for (NetworkThread::Channel::Event& item : channel->inbox)
            channel->pending.push(move(item));
        channel->inbox.clear();
    }
    if (channel->socket) {
        channel->socket->deliver();
    } else {
        channel->pending.clear();
        channel->pendingIndex = 0;
    }
    channel->release();
}

void NetworkWebSocket::deliver()
{
    using Kind = NetworkThread::Channel::Kind;
    NetworkThread::Channel* channel = m_channel;
    NetworkWebSocket* self = this;
    channel->retain();
    while (channel->socket == self && !self->isHeld() && channel->pendingIndex < channel->pending.size()) {
        NetworkThread::Channel::Event item = move(channel->pending[channel->pendingIndex++]);
        switch (item.kind) {
        case Kind::Open:
            if (m_phase == Phase::Connecting)
                m_phase = Phase::Open;
            m_delegate.onWebSocketOpen(bytesView(item.bytes, 0, item.amount), bytesView(item.bytes, item.amount, item.bytes.size()));
            break;
        case Kind::Message:
            m_delegate.onWebSocketMessage(item.bytes.data(), item.bytes.size(), item.flag);
            break;
        case Kind::Error:
            m_delegate.onWebSocketError();
            break;
        case Kind::Close:
            m_phase = Phase::Closed;
            detach(false);
            m_delegate.onWebSocketClose(item.code, bytesView(item.bytes, 0, item.bytes.size()), item.flag);
            break;
        case Kind::Cookie:
            if (m_network.cookies)
                m_network.cookies->setFromHeader(m_url, bytesView(item.bytes, 0, item.bytes.size()), m_cookieContext, platform::wallClockSeconds());
            break;
        case Kind::Drained:
            m_buffered -= item.amount < m_buffered ? item.amount : m_buffered;
            break;
        }
    }
    if (channel->pendingIndex == channel->pending.size()) {
        channel->pending.clear();
        channel->pendingIndex = 0;
    }
    channel->release();
}

}
