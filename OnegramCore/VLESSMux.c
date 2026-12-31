#include "VLESSMux.h"
#include "OGCoreSocket.h"
#include "OGCoreSupport.h"
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

enum {
    VLMuxPoolLimit = 32,
    VLMuxReadChunk = 16384,
    VLMuxIdleSeconds = 90,
    VLMuxWriteSeconds = 30,
    VLMuxConnectSeconds = 20,
    VLMuxWaitSeconds = 10
};

typedef enum {
    VLMuxStateConnecting = 0,
    VLMuxStateReady,
    VLMuxStateFailed
} VLMuxState;

struct VLMuxStream {
    VLMuxClient *client;
    VLMuxStream *leader;
    int32_t identifier;
    int references;
    int notify[2];
    int signaled;
    int detached;
    int rejected;
    int cancelled;
    int closed;
    int relaying;
};

struct VLMuxClient {
    VLMuxLimits limits;
    pthread_mutex_t lock;
    pthread_cond_t changed;
    VLMuxState state;
    OGCoreStream stream;
    OGCoreH2Connection *connection;
    VLMuxStream **streams;
    size_t streamCount;
    size_t streamCapacity;
    int references;
    int running;
    int listed;
    int32_t leftUsage;
    int32_t leftRequests;
    int64_t unreusableAt;
    int64_t idleSince;
};

struct VLMuxPool {
    char *identity;
    VLMuxLimits limits;
    int32_t concurrency;
    int32_t connections;
    int references;
    int classic;
    int64_t lastUsed;
    pthread_mutex_t lock;
    VLMuxClient **clients;
    size_t clientCount;
    size_t clientCapacity;
};

static pthread_mutex_t VLMuxRegistryLock = PTHREAD_MUTEX_INITIALIZER;
static pthread_mutex_t VLMuxSignalLock = PTHREAD_MUTEX_INITIALIZER;
static VLMuxPool *VLMuxRegistry[VLMuxPoolLimit];

static int64_t VLMuxNow(void)
{
    struct timeval now;
    gettimeofday(&now, NULL);
    return (int64_t)now.tv_sec * 1000 + now.tv_usec / 1000;
}

static int32_t VLMuxPick(VLMuxSpan span)
{
    if (span.to <= span.from) return span.from;
    return span.from + (int32_t)OGCoreRandomUniform((uint32_t)(span.to - span.from + 1));
}

void VLMuxDefaultLimits(VLMuxLimits *limits)
{
    memset(limits, 0, sizeof(*limits));
    limits->connections.from = limits->connections.to = 3;
    limits->requestTimes.from = 600;
    limits->requestTimes.to = 900;
    limits->reusableSeconds.from = 1800;
    limits->reusableSeconds.to = 3000;
    limits->keepAlive = 45;
    limits->pingTimeout = 15;
    limits->idlePing = 1;
}

static void VLMuxStreamRelease(VLMuxStream *stream)
{
    int last;
    pthread_mutex_lock(&VLMuxSignalLock);
    last = --stream->references == 0;
    pthread_mutex_unlock(&VLMuxSignalLock);
    if (!last) return;
    if (stream->notify[0] >= 0) close(stream->notify[0]);
    if (stream->notify[1] >= 0) close(stream->notify[1]);
    free(stream);
}

static void VLMuxStreamRetain(VLMuxStream *stream)
{
    pthread_mutex_lock(&VLMuxSignalLock);
    stream->references++;
    pthread_mutex_unlock(&VLMuxSignalLock);
}

static void VLMuxSignal(VLMuxStream *stream, int rejected)
{
    pthread_mutex_lock(&VLMuxSignalLock);
    if (rejected) stream->rejected = 1;
    if (!stream->signaled && !stream->closed && stream->notify[1] >= 0) {
        static const uint8_t mark = 1;
        if (OGCoreSocketSend(stream->notify[1], &mark, 1) == 1) stream->signaled = 1;
    }
    pthread_mutex_unlock(&VLMuxSignalLock);
}

static int VLMuxRejected(VLMuxStream *stream)
{
    int rejected;
    pthread_mutex_lock(&VLMuxSignalLock);
    rejected = stream->rejected || stream->cancelled;
    pthread_mutex_unlock(&VLMuxSignalLock);
    return rejected;
}

static void VLMuxSettle(VLMuxStream *stream)
{
    pthread_mutex_lock(&VLMuxSignalLock);
    if (stream->signaled && !stream->rejected) {
        uint8_t mark;
        ssize_t received = recv(stream->notify[0], &mark, 1, MSG_DONTWAIT);
        if (received == 0) stream->cancelled = 1;
        else stream->signaled = 0;
    }
    pthread_mutex_unlock(&VLMuxSignalLock);
}

static VLMuxStream *VLMuxLookup(VLMuxClient *client, int32_t identifier, size_t *index)
{
    for (size_t i = 0; i < client->streamCount; i++) {
        if (client->streams[i]->identifier == identifier) {
            if (index) *index = i;
            return client->streams[i];
        }
    }
    return NULL;
}

static void VLMuxForget(VLMuxClient *client, size_t index)
{
    memmove(client->streams + index, client->streams + index + 1, (client->streamCount - index - 1) * sizeof(*client->streams));
    client->streamCount--;
    if (!client->streamCount) client->idleSince = VLMuxNow();
}

static void VLMuxObserve(void *context, int32_t identifier, OGCoreH2Event event)
{
    VLMuxClient *client = context;
    size_t index = 0;
    VLMuxStream *stream = VLMuxLookup(client, identifier, &index);
    if (!stream) return;
    if (event == OGCoreH2EventUpdated) {
        if (!stream->detached) VLMuxSignal(stream, 0);
        return;
    }
    if (event == OGCoreH2EventRejected && stream->leader) VLMuxSignal(stream->leader, 1);
    if (stream->detached) {
        VLMuxForget(client, index);
        if (stream->leader) VLMuxStreamRelease(stream->leader);
        VLMuxStreamRelease(stream);
    } else if (event == OGCoreH2EventRejected) {
        VLMuxSignal(stream, 1);
    }
}

static void VLMuxClientUnreference(VLMuxClient *client)
{
    int last;
    pthread_mutex_lock(&client->lock);
    last = --client->references == 0;
    pthread_mutex_unlock(&client->lock);
    if (!last) return;
    OGCoreH2Destroy(client->connection);
    if (client->stream.close) client->stream.close(client->stream.context);
    free(client->streams);
    pthread_cond_destroy(&client->changed);
    pthread_mutex_destroy(&client->lock);
    free(client);
}

static void VLMuxCollapse(VLMuxClient *client)
{
    client->state = VLMuxStateFailed;
    for (size_t i = client->streamCount; i > 0; i--) {
        VLMuxStream *stream = client->streams[i - 1];
        if (stream->leader) VLMuxSignal(stream->leader, 1);
        if (stream->detached) {
            VLMuxForget(client, i - 1);
            if (stream->leader) VLMuxStreamRelease(stream->leader);
            VLMuxStreamRelease(stream);
        } else {
            VLMuxSignal(stream, 1);
        }
    }
    pthread_cond_broadcast(&client->changed);
}

static int VLMuxKeepAlive(VLMuxClient *client, const VLMuxLimits *limits)
{
    int64_t age = OGCoreH2PingAgeMillis(client->connection);
    if (limits->keepAlive <= 0) return 1;
    if (age >= 0) return age < (int64_t)(limits->pingTimeout > 0 ? limits->pingTimeout : 15) * 1000;
    if (!limits->idlePing && !client->streamCount) return 1;
    if (OGCoreH2IdleMillis(client->connection) >= (uint64_t)limits->keepAlive * 1000) return OGCoreH2SendPing(client->connection);
    return 1;
}

static void *VLMuxServe(void *context)
{
    VLMuxClient *client = context;
    const VLMuxLimits *limits = &client->limits;
    uint8_t *buffer = malloc(VLMuxReadChunk);
    int descriptor = client->stream.descriptor ? client->stream.descriptor(client->stream.context) : -1;
    int alive = buffer != NULL;
    while (alive) {
        struct pollfd item = {descriptor, POLLIN, 0};
        int buffered = client->stream.pending && client->stream.pending(client->stream.context);
        int ready = buffered ? 1 : poll(&item, 1, 2000);
        ssize_t received;
        if (ready < 0 && errno != EINTR) break;
        pthread_mutex_lock(&client->lock);
        alive = client->state == VLMuxStateReady && VLMuxKeepAlive(client, limits) &&
            (client->streamCount || client->running || VLMuxNow() - client->idleSince < (int64_t)VLMuxIdleSeconds * 1000);
        pthread_mutex_unlock(&client->lock);
        if (!alive || ready <= 0) continue;
        received = client->stream.read(client->stream.context, buffer, VLMuxReadChunk);
        if (received == OGCoreStreamAgain) continue;
        if (received <= 0) break;
        pthread_mutex_lock(&client->lock);
        alive = client->state == VLMuxStateReady && OGCoreH2Feed(client->connection, buffer, (size_t)received);
        pthread_cond_broadcast(&client->changed);
        pthread_mutex_unlock(&client->lock);
    }
    pthread_mutex_lock(&client->lock);
    VLMuxCollapse(client);
    pthread_mutex_unlock(&client->lock);
    free(buffer);
    VLMuxClientUnreference(client);
    return NULL;
}

static int VLMuxClientUsable(VLMuxClient *client, int64_t now)
{
    int usable;
    pthread_mutex_lock(&client->lock);
    usable = client->state != VLMuxStateFailed && client->leftUsage != 0 && client->leftRequests > 0 &&
        (!client->unreusableAt || now <= client->unreusableAt) &&
        (client->state == VLMuxStateConnecting || OGCoreH2CanOpen(client->connection));
    pthread_mutex_unlock(&client->lock);
    return usable;
}

static void VLMuxClientRetire(VLMuxClient *client)
{
    int idle;
    int descriptor = -1;
    pthread_mutex_lock(&client->lock);
    client->listed = 0;
    idle = !client->running && !client->streamCount && client->state == VLMuxStateReady;
    if (idle && client->stream.descriptor) descriptor = client->stream.descriptor(client->stream.context);
    pthread_mutex_unlock(&client->lock);
    if (descriptor >= 0) shutdown(descriptor, SHUT_RDWR);
    VLMuxClientUnreference(client);
}

static void VLMuxPoolSweep(VLMuxPool *pool, int64_t now)
{
    for (size_t i = 0; i < pool->clientCount;) {
        VLMuxClient *client = pool->clients[i];
        if (VLMuxClientUsable(client, now)) {
            i++;
            continue;
        }
        memmove(pool->clients + i, pool->clients + i + 1, (pool->clientCount - i - 1) * sizeof(*pool->clients));
        pool->clientCount--;
        VLMuxClientRetire(client);
    }
}

VLMuxPool *VLMuxPoolShared(const char *identity, const VLMuxLimits *limits)
{
    VLMuxPool *pool = NULL;
    int vacant = -1, oldest = -1;
    pthread_mutex_lock(&VLMuxRegistryLock);
    for (int i = 0; i < VLMuxPoolLimit && !pool; i++) {
        VLMuxPool *candidate = VLMuxRegistry[i];
        if (candidate) {
            pthread_mutex_lock(&candidate->lock);
            VLMuxPoolSweep(candidate, VLMuxNow());
            pthread_mutex_unlock(&candidate->lock);
        }
        if (!candidate) {
            if (vacant < 0) vacant = i;
        } else if (strcmp(candidate->identity, identity) == 0) {
            pool = candidate;
        } else if (oldest < 0 || candidate->lastUsed < VLMuxRegistry[oldest]->lastUsed) {
            oldest = i;
        }
    }
    if (!pool && vacant < 0 && oldest >= 0) {
        VLMuxPool *retired = VLMuxRegistry[oldest];
        size_t active;
        pthread_mutex_lock(&retired->lock);
        active = retired->clientCount + (size_t)retired->references;
        pthread_mutex_unlock(&retired->lock);
        if (!active) {
            pthread_mutex_destroy(&retired->lock);
            free(retired->clients);
            free(retired->identity);
            free(retired);
            VLMuxRegistry[oldest] = NULL;
            vacant = oldest;
        }
    }
    if (!pool && vacant >= 0 && (pool = calloc(1, sizeof(*pool)))) {
        pool->identity = strdup(identity);
        pool->limits = *limits;
        pool->concurrency = VLMuxPick(limits->concurrency);
        pool->connections = VLMuxPick(limits->connections);
        if (!pool->identity || pthread_mutex_init(&pool->lock, NULL) != 0) {
            free(pool->identity);
            free(pool);
            pool = NULL;
        } else {
            VLMuxRegistry[vacant] = pool;
        }
    }
    if (pool) {
        pool->lastUsed = VLMuxNow();
        pool->references++;
    }
    pthread_mutex_unlock(&VLMuxRegistryLock);
    return pool;
}

void VLMuxPoolRelease(VLMuxPool *pool)
{
    if (!pool) return;
    pthread_mutex_lock(&VLMuxRegistryLock);
    pool->references--;
    pthread_mutex_unlock(&VLMuxRegistryLock);
}

int VLMuxPoolClassic(VLMuxPool *pool)
{
    int classic;
    pthread_mutex_lock(&pool->lock);
    classic = pool->classic;
    pthread_mutex_unlock(&pool->lock);
    return classic;
}

void VLMuxPoolSetClassic(VLMuxPool *pool)
{
    pthread_mutex_lock(&pool->lock);
    pool->classic = 1;
    pthread_mutex_unlock(&pool->lock);
}

static VLMuxClient *VLMuxClientCreate(VLMuxPool *pool)
{
    VLMuxClient *client = calloc(1, sizeof(*client));
    int32_t value;
    if (!client) return NULL;
    if (pool->clientCount == pool->clientCapacity) {
        size_t capacity = pool->clientCapacity ? pool->clientCapacity * 2 : 4;
        VLMuxClient **clients = realloc(pool->clients, capacity * sizeof(*clients));
        if (!clients) {
            free(client);
            return NULL;
        }
        pool->clients = clients;
        pool->clientCapacity = capacity;
    }
    if (pthread_mutex_init(&client->lock, NULL) != 0) {
        free(client);
        return NULL;
    }
    if (pthread_cond_init(&client->changed, NULL) != 0) {
        pthread_mutex_destroy(&client->lock);
        free(client);
        return NULL;
    }
    client->limits = pool->limits;
    client->references = 1;
    client->listed = 1;
    client->leftUsage = -1;
    client->leftRequests = INT32_MAX;
    client->idleSince = VLMuxNow();
    if ((value = VLMuxPick(pool->limits.reuseTimes)) > 0) client->leftUsage = value - 1;
    if ((value = VLMuxPick(pool->limits.requestTimes)) > 0) client->leftRequests = value;
    if ((value = VLMuxPick(pool->limits.reusableSeconds)) > 0) client->unreusableAt = VLMuxNow() + (int64_t)value * 1000;
    pool->clients[pool->clientCount++] = client;
    return client;
}

VLMuxClient *VLMuxPoolAcquire(VLMuxPool *pool, int *dial)
{
    VLMuxClient *chosen = NULL;
    VLMuxClient **candidates;
    size_t candidateCount = 0;
    int64_t now = VLMuxNow();
    *dial = 0;
    pthread_mutex_lock(&pool->lock);
    VLMuxPoolSweep(pool, now);
    candidates = pool->clientCount ? malloc(pool->clientCount * sizeof(*candidates)) : NULL;
    if (pool->clientCount && candidates && !(pool->connections > 0 && pool->clientCount < (size_t)pool->connections)) {
        for (size_t i = 0; i < pool->clientCount; i++) {
            VLMuxClient *client = pool->clients[i];
            int available;
            pthread_mutex_lock(&client->lock);
            available = pool->concurrency <= 0 || client->running < pool->concurrency;
            pthread_mutex_unlock(&client->lock);
            if (available) candidates[candidateCount++] = client;
        }
    }
    if (candidateCount) {
        chosen = candidates[OGCoreRandomUniform((uint32_t)candidateCount)];
    } else if ((chosen = VLMuxClientCreate(pool))) {
        *dial = 1;
    }
    free(candidates);
    if (chosen) {
        pthread_mutex_lock(&chosen->lock);
        if (!*dial && chosen->leftUsage > 0) chosen->leftUsage--;
        chosen->running++;
        chosen->references++;
        pthread_mutex_unlock(&chosen->lock);
    }
    pthread_mutex_unlock(&pool->lock);
    return chosen;
}

int VLMuxClientAttach(VLMuxClient *client, const OGCoreStream *stream)
{
    const VLMuxLimits *limits = &client->limits;
    pthread_t thread;
    int attached;
    pthread_mutex_lock(&client->lock);
    client->stream = *stream;
    client->connection = OGCoreH2CreateWithWindow(stream, 0, limits->streamWindow);
    attached = client->connection != NULL;
    if (attached) {
        OGCoreH2Observe(client->connection, VLMuxObserve, client);
        client->references++;
        client->state = VLMuxStateReady;
        client->idleSince = VLMuxNow();
        if (pthread_create(&thread, NULL, VLMuxServe, client) != 0) {
            client->references--;
            attached = 0;
        } else {
            pthread_detach(thread);
        }
    }
    if (!attached) client->state = VLMuxStateFailed;
    pthread_cond_broadcast(&client->changed);
    pthread_mutex_unlock(&client->lock);
    return attached;
}

void VLMuxClientAbandon(VLMuxClient *client)
{
    pthread_mutex_lock(&client->lock);
    client->state = VLMuxStateFailed;
    pthread_cond_broadcast(&client->changed);
    pthread_mutex_unlock(&client->lock);
}

static void VLMuxDeadline(struct timespec *deadline, int seconds)
{
    struct timeval now;
    gettimeofday(&now, NULL);
    deadline->tv_sec = now.tv_sec + seconds;
    deadline->tv_nsec = (long)now.tv_usec * 1000;
}

int VLMuxClientAwait(VLMuxClient *client)
{
    struct timespec deadline;
    int ready;
    VLMuxDeadline(&deadline, VLMuxConnectSeconds);
    pthread_mutex_lock(&client->lock);
    while (client->state == VLMuxStateConnecting) {
        if (pthread_cond_timedwait(&client->changed, &client->lock, &deadline) == ETIMEDOUT) break;
    }
    ready = client->state == VLMuxStateReady;
    pthread_mutex_unlock(&client->lock);
    return ready;
}

int VLMuxClientSpend(VLMuxClient *client)
{
    int reusable;
    pthread_mutex_lock(&client->lock);
    reusable = --client->leftRequests > 0 && (!client->unreusableAt || VLMuxNow() <= client->unreusableAt) && client->state == VLMuxStateReady;
    pthread_mutex_unlock(&client->lock);
    return reusable;
}

void VLMuxClientRelease(VLMuxClient *client)
{
    int descriptor = -1;
    if (!client) return;
    pthread_mutex_lock(&client->lock);
    client->running--;
    if (!client->running && !client->streamCount) client->idleSince = VLMuxNow();
    if (!client->listed && !client->running && !client->streamCount && client->state == VLMuxStateReady && client->stream.descriptor)
        descriptor = client->stream.descriptor(client->stream.context);
    pthread_mutex_unlock(&client->lock);
    if (descriptor >= 0) shutdown(descriptor, SHUT_RDWR);
    VLMuxClientUnreference(client);
}

static int VLMuxWaitOpen(VLMuxClient *client)
{
    struct timespec deadline;
    VLMuxDeadline(&deadline, VLMuxWriteSeconds);
    while (client->state == VLMuxStateReady && !OGCoreH2CanOpen(client->connection) && !OGCoreH2Failed(client->connection)) {
        if (pthread_cond_timedwait(&client->changed, &client->lock, &deadline) == ETIMEDOUT) return 0;
    }
    return client->state == VLMuxStateReady && OGCoreH2CanOpen(client->connection);
}

static VLMuxStream *VLMuxStreamCreate(VLMuxClient *client, int detached, int observed)
{
    VLMuxStream *stream = calloc(1, sizeof(*stream));
    if (!stream) return NULL;
    stream->client = client;
    stream->references = 1;
    stream->detached = detached;
    stream->notify[0] = stream->notify[1] = -1;
    if (observed) {
        struct timeval wait = {VLMuxWaitSeconds, 0};
        int flags;
        if (socketpair(AF_UNIX, SOCK_STREAM, 0, stream->notify) != 0) {
            stream->notify[0] = stream->notify[1] = -1;
            VLMuxStreamRelease(stream);
            return NULL;
        }
        OGCoreSocketPrepare(stream->notify[0]);
        OGCoreSocketPrepare(stream->notify[1]);
        fcntl(stream->notify[0], F_SETFD, FD_CLOEXEC);
        fcntl(stream->notify[1], F_SETFD, FD_CLOEXEC);
        flags = fcntl(stream->notify[1], F_GETFL, 0);
        if (flags >= 0) fcntl(stream->notify[1], F_SETFL, flags | O_NONBLOCK);
        setsockopt(stream->notify[0], SOL_SOCKET, SO_RCVTIMEO, &wait, sizeof(wait));
    }
    return stream;
}

static int32_t VLMuxRegister(VLMuxClient *client, VLMuxStream *stream, VLMuxStream *leader, const OGCoreH2Header *headers, size_t count, int endStream)
{
    if (!VLMuxWaitOpen(client)) return -1;
    if (client->streamCount == client->streamCapacity) {
        size_t capacity = client->streamCapacity ? client->streamCapacity * 2 : 16;
        VLMuxStream **streams = realloc(client->streams, capacity * sizeof(*streams));
        if (!streams) return -1;
        client->streams = streams;
        client->streamCapacity = capacity;
    }
    stream->identifier = OGCoreH2Request(client->connection, headers, count, endStream, leader != NULL);
    if (stream->identifier <= 0) {
        if (OGCoreH2Failed(client->connection)) VLMuxCollapse(client);
        return -1;
    }
    if (leader) {
        VLMuxStreamRetain(leader);
        stream->leader = leader;
    }
    client->streams[client->streamCount++] = stream;
    return stream->identifier;
}

VLMuxStream *VLMuxOpen(VLMuxClient *client, VLMuxStream *leader, const OGCoreH2Header *headers, size_t count, int endStream)
{
    VLMuxStream *stream = VLMuxStreamCreate(client, 0, leader == NULL);
    int32_t identifier;
    if (!stream) return NULL;
    pthread_mutex_lock(&client->lock);
    identifier = VLMuxRegister(client, stream, leader, headers, count, endStream);
    pthread_mutex_unlock(&client->lock);
    if (identifier > 0) return stream;
    VLMuxStreamRelease(stream);
    return NULL;
}

static int VLMuxTransmit(VLMuxClient *client, int32_t identifier, const uint8_t *bytes, size_t length, int endStream)
{
    struct timespec deadline;
    size_t offset = 0;
    VLMuxDeadline(&deadline, VLMuxWriteSeconds);
    while (offset < length || endStream) {
        int64_t window;
        size_t chunk;
        if (client->state != VLMuxStateReady) return 0;
        window = OGCoreH2SendWindow(client->connection, identifier);
        if (window < 0) return 0;
        if (offset == length) return OGCoreH2Send(client->connection, identifier, NULL, 0, 1);
        if (window == 0) {
            if (pthread_cond_timedwait(&client->changed, &client->lock, &deadline) == ETIMEDOUT) return 0;
            continue;
        }
        chunk = length - offset < (size_t)window ? length - offset : (size_t)window;
        if (!OGCoreH2Send(client->connection, identifier, bytes + offset, chunk, endStream && offset + chunk == length)) return 0;
        offset += chunk;
        if (offset == length) break;
        VLMuxDeadline(&deadline, VLMuxWriteSeconds);
    }
    return 1;
}

static void VLMuxDiscard(VLMuxClient *client, int32_t identifier)
{
    size_t index = 0;
    VLMuxStream *stream = VLMuxLookup(client, identifier, &index);
    if (!stream) return;
    OGCoreH2Close(client->connection, identifier);
    VLMuxForget(client, index);
    if (stream->leader) VLMuxStreamRelease(stream->leader);
    VLMuxStreamRelease(stream);
}

int VLMuxPost(VLMuxClient *client, VLMuxStream *leader, const OGCoreH2Header *headers, size_t count, const uint8_t *body, size_t length)
{
    VLMuxStream *stream = VLMuxStreamCreate(client, 1, 0);
    int32_t identifier;
    int sent;
    if (!stream) return 0;
    pthread_mutex_lock(&client->lock);
    identifier = VLMuxRegister(client, stream, leader, headers, count, !length);
    if (identifier <= 0) {
        pthread_mutex_unlock(&client->lock);
        VLMuxStreamRelease(stream);
        return 0;
    }
    sent = !length || VLMuxTransmit(client, identifier, body, length, 1);
    if (!sent) {
        VLMuxDiscard(client, identifier);
        if (OGCoreH2Failed(client->connection)) VLMuxCollapse(client);
    }
    pthread_mutex_unlock(&client->lock);
    return sent && !VLMuxRejected(leader);
}

int VLMuxSend(VLMuxStream *stream, const uint8_t *bytes, size_t length, int endStream)
{
    VLMuxClient *client = stream->client;
    int sent;
    if (VLMuxRejected(stream) || (stream->leader && VLMuxRejected(stream->leader))) return 0;
    pthread_mutex_lock(&client->lock);
    sent = VLMuxLookup(client, stream->identifier, NULL) && VLMuxTransmit(client, stream->identifier, bytes, length, endStream);
    if (!sent && client->connection && OGCoreH2Failed(client->connection)) VLMuxCollapse(client);
    pthread_mutex_unlock(&client->lock);
    return sent;
}

ssize_t VLMuxReceive(VLMuxStream *stream, uint8_t *bytes, size_t capacity)
{
    VLMuxClient *client = stream->client;
    int waited = 0;
    for (;;) {
        ssize_t received;
        uint8_t mark;
        if (VLMuxRejected(stream)) return -1;
        pthread_mutex_lock(&client->lock);
        received = client->state == VLMuxStateFailed ? -1 : OGCoreH2Receive(client->connection, stream->identifier, bytes, capacity);
        if (received == OGCoreStreamAgain) VLMuxSettle(stream);
        else if (received > 0 && !OGCoreH2Buffered(client->connection, stream->identifier)) VLMuxSettle(stream);
        if (received == -1 && client->state == VLMuxStateReady && OGCoreH2Failed(client->connection)) VLMuxCollapse(client);
        pthread_mutex_unlock(&client->lock);
        if (received != OGCoreStreamAgain) return received;
        if (VLMuxRejected(stream)) return -1;
        if (waited || stream->relaying) return OGCoreStreamAgain;
        received = recv(stream->notify[0], &mark, 1, MSG_PEEK);
        if (received == 0) return -1;
        if (received < 0 && errno != EINTR) return -1;
        waited = 1;
    }
}

int VLMuxStatus(VLMuxStream *stream)
{
    VLMuxClient *client = stream->client;
    int status;
    pthread_mutex_lock(&client->lock);
    status = client->connection ? OGCoreH2Status(client->connection, stream->identifier) : 0;
    pthread_mutex_unlock(&client->lock);
    return status;
}

int VLMuxGRPCStatus(VLMuxStream *stream)
{
    VLMuxClient *client = stream->client;
    int status;
    pthread_mutex_lock(&client->lock);
    status = client->connection ? OGCoreH2GRPCStatus(client->connection, stream->identifier) : -1;
    pthread_mutex_unlock(&client->lock);
    return status;
}

void VLMuxStartRelay(VLMuxStream *stream)
{
    stream->relaying = 1;
}

int VLMuxDescriptor(VLMuxStream *stream)
{
    return stream->notify[0];
}

void VLMuxClose(VLMuxStream *stream)
{
    VLMuxClient *client;
    size_t index = 0;
    if (!stream) return;
    client = stream->client;
    pthread_mutex_lock(&client->lock);
    if (VLMuxLookup(client, stream->identifier, &index) == stream) {
        if (client->connection && client->state == VLMuxStateReady) OGCoreH2Close(client->connection, stream->identifier);
        VLMuxForget(client, index);
        if (stream->leader) VLMuxStreamRelease(stream->leader);
        stream->leader = NULL;
    }
    pthread_mutex_unlock(&client->lock);
    pthread_mutex_lock(&VLMuxSignalLock);
    stream->closed = 1;
    pthread_mutex_unlock(&VLMuxSignalLock);
    VLMuxStreamRelease(stream);
}
