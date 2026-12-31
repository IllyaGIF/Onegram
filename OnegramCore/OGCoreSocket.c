#include "OGCoreSocket.h"
#include <sys/socket.h>
#include <sys/select.h>
#include <sys/time.h>
#include <poll.h>
#include <pthread.h>
#include <strings.h>
#include <arpa/inet.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <net/if.h>
#include <ifaddrs.h>
#include <netdb.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>

#ifndef IPPROTO_ICMPV6
#define IPPROTO_ICMPV6 58
#endif

const char *OGCoreSocketRevision(void)
{
    return "socket-lease-2";
}

int OGCoreSocketPrepare(int fd)
{
#if defined(SO_NOSIGPIPE)
    int one = 1;
    return setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
#elif defined(MSG_NOSIGNAL)
    return fcntl(fd, F_GETFD) < 0 ? -1 : 0;
#else
#error Socket writes require SO_NOSIGPIPE or MSG_NOSIGNAL
#endif
}

int OGCoreSocketDuplicate(int fd)
{
    int duplicate;
    do {
        duplicate = dup(fd);
    } while (duplicate < 0 && errno == EINTR);
    if (duplicate < 0) return -1;
    if (fcntl(duplicate, F_SETFD, FD_CLOEXEC) < 0 || OGCoreSocketPrepare(duplicate) < 0) {
        int failure = errno;
        close(duplicate);
        errno = failure;
        return -1;
    }
    return duplicate;
}

ssize_t OGCoreSocketSend(int fd, const void *bytes, size_t size)
{
#if defined(MSG_NOSIGNAL)
    return send(fd, bytes, size, MSG_NOSIGNAL);
#else
    if (OGCoreSocketPrepare(fd) < 0) return -1;
    return send(fd, bytes, size, 0);
#endif
}

static double OGCoreSocketNow(void)
{
    struct timeval now;
    gettimeofday(&now, NULL);
    return now.tv_sec + now.tv_usec / 1e6;
}

static OGCoreConnectFailure OGCoreSocketFailureForError(int error)
{
    switch (error) {
        case ECONNREFUSED:
        case ECONNRESET:
            return OGCoreConnectRefused;
        case ENETUNREACH:
        case EHOSTUNREACH:
        case ENETDOWN:
        case EHOSTDOWN:
        case EADDRNOTAVAIL:
            return OGCoreConnectUnreachable;
        case ETIMEDOUT:
            return OGCoreConnectTimedOut;
        default:
            return OGCoreConnectFailed;
    }
}

static int OGCoreSocketFailureRank(OGCoreConnectFailure failure)
{
    switch (failure) {
        case OGCoreConnectRefused: return 4;
        case OGCoreConnectUnreachable: return 3;
        case OGCoreConnectTimedOut: return 2;
        default: return 1;
    }
}

static int OGCoreSocketWait(int fd, int writable, double deadline)
{
    for (;;) {
        double remaining = deadline - OGCoreSocketNow();
        struct pollfd item;
        int count;
        if (remaining <= 0) return 0;
        item.fd = fd;
        item.events = writable ? POLLOUT : POLLIN;
        item.revents = 0;
        count = poll(&item, 1, (int)(remaining * 1000.0) + 1);
        if (count < 0 && errno == EINTR) continue;
        return count;
    }
}

enum {
    OGCoreResolverCacheSize = 64,
    OGCoreResolverJobLimit = 32
};

static const double OGCoreResolverFreshSeconds = 30.0;
static const double OGCoreResolverStaleSeconds = 600.0;
static const double OGCoreConnectStagger = 0.25;
static const double OGCoreCooldownBase = 1.0;
static const double OGCoreCooldownLimit = 60.0;
static const double OGCoreNetworkCheckInterval = 1.0;

enum {
    OGCoreCooldownSize = 64,
    OGCoreNetworkInterfaceLimit = 32
};

typedef struct {
    char host[256];
    OGCoreSocketAddress addresses[OGCoreSocketAddressLimit];
    int count;
    double resolvedAt;
    int family;
    OGCoreSocketAddress preferred;
} OGCoreResolverEntry;

typedef struct OGCoreResolverJob {
    struct OGCoreResolverJob *next;
    char host[256];
    int references;
    int finished;
    int status;
    OGCoreSocketAddress addresses[OGCoreSocketAddressLimit];
    int count;
} OGCoreResolverJob;

typedef struct {
    OGCoreSocketAddress address;
    int failures;
    double until;
} OGCoreCooldownEntry;

static pthread_mutex_t OGCoreResolverLock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t OGCoreResolverChanged = PTHREAD_COND_INITIALIZER;
static OGCoreResolverEntry OGCoreResolverCache[OGCoreResolverCacheSize];
static OGCoreResolverJob *OGCoreResolverJobs;
static int OGCoreResolverJobCount;
static OGCoreCooldownEntry OGCoreCooldowns[OGCoreCooldownSize];
static uint64_t OGCoreNetworkSignatureValue;
static unsigned long OGCoreNetworkGenerationValue;
static double OGCoreNetworkCheckedAt;
static int OGCoreNetworkObserved;

static OGCoreResolverEntry *OGCoreResolverFind(const char *host, int create)
{
    OGCoreResolverEntry *oldest = &OGCoreResolverCache[0];
    for (int i = 0; i < OGCoreResolverCacheSize; i++) {
        OGCoreResolverEntry *entry = &OGCoreResolverCache[i];
        if (entry->host[0] && strcasecmp(entry->host, host) == 0) return entry;
        if (!entry->host[0] || (oldest->host[0] && entry->resolvedAt < oldest->resolvedAt)) oldest = entry;
    }
    if (!create) return NULL;
    memset(oldest, 0, sizeof(*oldest));
    snprintf(oldest->host, sizeof(oldest->host), "%s", host);
    return oldest;
}

static int OGCoreResolverCollect(struct addrinfo *list, OGCoreSocketAddress *addresses, int capacity)
{
    int count = 0;
    for (struct addrinfo *item = list; item && count < capacity; item = item->ai_next) {
        int duplicate = 0;
        if ((item->ai_family != AF_INET && item->ai_family != AF_INET6) || item->ai_addrlen > sizeof(struct sockaddr_storage)) continue;
        for (int i = 0; i < count && !duplicate; i++)
            duplicate = addresses[i].length == item->ai_addrlen && memcmp(&addresses[i].storage, item->ai_addr, item->ai_addrlen) == 0;
        if (duplicate) continue;
        memset(&addresses[count], 0, sizeof(addresses[count]));
        memcpy(&addresses[count].storage, item->ai_addr, item->ai_addrlen);
        addresses[count].length = (socklen_t)item->ai_addrlen;
        count++;
    }
    return count;
}

static void OGCoreResolverUnlink(OGCoreResolverJob *job)
{
    OGCoreResolverJob **link = &OGCoreResolverJobs;
    while (*link && *link != job) link = &(*link)->next;
    if (*link) {
        *link = job->next;
        OGCoreResolverJobCount--;
    }
    job->next = NULL;
}

int OGCoreSocketHasNetwork(void)
{
    struct ifaddrs *list = NULL;
    int found = 0;
    if (getifaddrs(&list) != 0) return 1;
    for (struct ifaddrs *item = list; item && !found; item = item->ifa_next) {
        if (!item->ifa_addr || !item->ifa_name || !(item->ifa_flags & IFF_UP) || (item->ifa_flags & IFF_LOOPBACK)) continue;
        if (strncmp(item->ifa_name, "utun", 4) == 0 || strncmp(item->ifa_name, "awdl", 4) == 0 || strncmp(item->ifa_name, "llw", 3) == 0) continue;
        if (item->ifa_addr->sa_family == AF_INET)
            found = ntohl(((const struct sockaddr_in *)item->ifa_addr)->sin_addr.s_addr) >> 16 != 0xa9fe;
        else if (item->ifa_addr->sa_family == AF_INET6)
            found = !IN6_IS_ADDR_LINKLOCAL(&((const struct sockaddr_in6 *)item->ifa_addr)->sin6_addr);
    }
    freeifaddrs(list);
    return found;
}

static void *OGCoreResolverWork(void *context)
{
    OGCoreResolverJob *job = context;
    struct addrinfo hints, *list = NULL;
    OGCoreSocketAddress addresses[OGCoreSocketAddressLimit];
    int status, count = 0;
    memset(&hints, 0, sizeof(hints));
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = SOCK_STREAM;
    hints.ai_protocol = IPPROTO_TCP;
    status = getaddrinfo(job->host, NULL, &hints, &list);
    if (status == 0 && list) count = OGCoreResolverCollect(list, addresses, OGCoreSocketAddressLimit);
    if (list) freeaddrinfo(list);
    pthread_mutex_lock(&OGCoreResolverLock);
    job->status = status == 0 && !count ? EAI_NONAME : status;
    job->count = count;
    if (count) memcpy(job->addresses, addresses, sizeof(addresses[0]) * (size_t)count);
    job->finished = 1;
    if (count) {
        OGCoreResolverEntry *entry = OGCoreResolverFind(job->host, 1);
        memcpy(entry->addresses, addresses, sizeof(addresses[0]) * (size_t)count);
        entry->count = count;
        entry->resolvedAt = OGCoreSocketNow();
    }
    OGCoreResolverUnlink(job);
    pthread_cond_broadcast(&OGCoreResolverChanged);
    if (--job->references == 0) free(job);
    pthread_mutex_unlock(&OGCoreResolverLock);
    return NULL;
}

static void OGCoreSocketSetPort(OGCoreSocketAddress *address, unsigned short port)
{
    if (address->storage.ss_family == AF_INET) ((struct sockaddr_in *)&address->storage)->sin_port = htons(port);
    else if (address->storage.ss_family == AF_INET6) ((struct sockaddr_in6 *)&address->storage)->sin6_port = htons(port);
}

static int OGCoreSocketNumeric(const char *host, OGCoreSocketAddress *address)
{
    struct sockaddr_in v4;
    struct sockaddr_in6 v6;
    const char *text = host;
    char trimmed[64];
    size_t length = strlen(host);
    if (length > 2 && host[0] == '[' && host[length - 1] == ']' && length - 2 < sizeof(trimmed)) {
        memcpy(trimmed, host + 1, length - 2);
        trimmed[length - 2] = 0;
        text = trimmed;
    }
    memset(address, 0, sizeof(*address));
    memset(&v4, 0, sizeof(v4));
    memset(&v6, 0, sizeof(v6));
    if (inet_pton(AF_INET, text, &v4.sin_addr) == 1) {
        v4.sin_family = AF_INET;
        memcpy(&address->storage, &v4, sizeof(v4));
        address->length = sizeof(v4);
        return 1;
    }
    if (inet_pton(AF_INET6, text, &v6.sin6_addr) == 1) {
        v6.sin6_family = AF_INET6;
        memcpy(&address->storage, &v6, sizeof(v6));
        address->length = sizeof(v6);
        return 1;
    }
    return 0;
}

static int OGCoreResolverCopy(const OGCoreSocketAddress *source, int available, OGCoreSocketAddress *addresses, int capacity)
{
    int count = available < capacity ? available : capacity;
    if (count > 0) memcpy(addresses, source, sizeof(addresses[0]) * (size_t)count);
    return count;
}

static uint64_t OGCoreSocketHash(uint64_t hash, const void *bytes, size_t length)
{
    const uint8_t *p = bytes;
    for (size_t i = 0; i < length; i++) {
        hash ^= p[i];
        hash *= 1099511628211ULL;
    }
    return hash;
}

static int OGCoreSocketCompareHashes(const void *a, const void *b)
{
    uint64_t x = *(const uint64_t *)a, y = *(const uint64_t *)b;
    return x < y ? -1 : x > y;
}

static uint64_t OGCoreSocketNetworkSignature(void)
{
    struct ifaddrs *list = NULL;
    uint64_t entries[OGCoreNetworkInterfaceLimit], signature = 1469598103934665603ULL;
    int count = 0;
    if (getifaddrs(&list) != 0) return 0;
    for (struct ifaddrs *item = list; item && count < OGCoreNetworkInterfaceLimit; item = item->ifa_next) {
        uint64_t entry = 1469598103934665603ULL;
        int family;
        if (!item->ifa_addr || !item->ifa_name || !(item->ifa_flags & IFF_UP) || (item->ifa_flags & IFF_LOOPBACK)) continue;
        family = item->ifa_addr->sa_family;
        if (family == AF_INET6) {
            const struct in6_addr *address = &((const struct sockaddr_in6 *)item->ifa_addr)->sin6_addr;
            if (IN6_IS_ADDR_LINKLOCAL(address) || IN6_IS_ADDR_LOOPBACK(address)) continue;
        } else if (family != AF_INET) {
            continue;
        }
        entry = OGCoreSocketHash(entry, item->ifa_name, strlen(item->ifa_name));
        entry = OGCoreSocketHash(entry, &family, sizeof(family));
        if (family == AF_INET && strncmp(item->ifa_name, "pdp_ip", 6) != 0)
            entry = OGCoreSocketHash(entry, &((const struct sockaddr_in *)item->ifa_addr)->sin_addr, sizeof(struct in_addr));
        entries[count++] = entry;
    }
    freeifaddrs(list);
    qsort(entries, (size_t)count, sizeof(entries[0]), OGCoreSocketCompareHashes);
    for (int i = 0; i < count; i++)
        if (!i || entries[i] != entries[i - 1]) signature = OGCoreSocketHash(signature, &entries[i], sizeof(entries[i]));
    return signature;
}

static void OGCoreSocketObserveNetwork(void)
{
    uint64_t signature;
    double now = OGCoreSocketNow();
    pthread_mutex_lock(&OGCoreResolverLock);
    if (OGCoreNetworkObserved && now - OGCoreNetworkCheckedAt < OGCoreNetworkCheckInterval) {
        pthread_mutex_unlock(&OGCoreResolverLock);
        return;
    }
    OGCoreNetworkCheckedAt = now;
    pthread_mutex_unlock(&OGCoreResolverLock);
    signature = OGCoreSocketNetworkSignature();
    pthread_mutex_lock(&OGCoreResolverLock);
    if (OGCoreNetworkObserved && signature != OGCoreNetworkSignatureValue) {
        OGCoreNetworkGenerationValue++;
        memset(OGCoreCooldowns, 0, sizeof(OGCoreCooldowns));
        for (int i = 0; i < OGCoreResolverCacheSize; i++) {
            OGCoreResolverEntry *entry = &OGCoreResolverCache[i];
            entry->family = 0;
            memset(&entry->preferred, 0, sizeof(entry->preferred));
            if (entry->resolvedAt > now - OGCoreResolverFreshSeconds) entry->resolvedAt = now - OGCoreResolverFreshSeconds;
        }
    }
    OGCoreNetworkSignatureValue = signature;
    OGCoreNetworkObserved = 1;
    pthread_mutex_unlock(&OGCoreResolverLock);
}

unsigned long OGCoreSocketNetworkGeneration(void)
{
    unsigned long generation;
    OGCoreSocketObserveNetwork();
    pthread_mutex_lock(&OGCoreResolverLock);
    generation = OGCoreNetworkGenerationValue;
    pthread_mutex_unlock(&OGCoreResolverLock);
    return generation;
}

int OGCoreSocketResolve(const char *host, unsigned short port, double timeout, OGCoreSocketAddress *addresses, int capacity, OGCoreConnectFailure *failure)
{
    OGCoreResolverEntry *entry;
    OGCoreResolverJob *job;
    double deadline = OGCoreSocketNow() + (timeout > 0 ? timeout : 5.0);
    int count = 0, status = EAI_AGAIN;
    if (failure) *failure = OGCoreConnectOK;
    if (!host || !*host || strlen(host) >= sizeof(entry->host) || capacity <= 0) {
        if (failure) *failure = OGCoreConnectNoAddress;
        return 0;
    }
    if (OGCoreSocketNumeric(host, &addresses[0])) {
        OGCoreSocketSetPort(&addresses[0], port);
        return 1;
    }
    pthread_mutex_lock(&OGCoreResolverLock);
    entry = OGCoreResolverFind(host, 0);
    if (entry && entry->count && OGCoreSocketNow() - entry->resolvedAt < OGCoreResolverFreshSeconds) {
        count = OGCoreResolverCopy(entry->addresses, entry->count, addresses, capacity);
        pthread_mutex_unlock(&OGCoreResolverLock);
        for (int i = 0; i < count; i++) OGCoreSocketSetPort(&addresses[i], port);
        return count;
    }
    for (job = OGCoreResolverJobs; job && strcasecmp(job->host, host) != 0; job = job->next) {}
    if (!job && OGCoreResolverJobCount < OGCoreResolverJobLimit) {
        pthread_t thread;
        pthread_attr_t attributes;
        job = calloc(1, sizeof(*job));
        if (job) {
            snprintf(job->host, sizeof(job->host), "%s", host);
            job->references = 1;
            job->next = OGCoreResolverJobs;
            OGCoreResolverJobs = job;
            OGCoreResolverJobCount++;
            pthread_attr_init(&attributes);
            pthread_attr_setdetachstate(&attributes, PTHREAD_CREATE_DETACHED);
            if (pthread_create(&thread, &attributes, OGCoreResolverWork, job) != 0) {
                OGCoreResolverUnlink(job);
                free(job);
                job = NULL;
            }
            pthread_attr_destroy(&attributes);
        }
    }
    if (job) {
        job->references++;
        while (!job->finished) {
            struct timespec until;
            double now = OGCoreSocketNow();
            if (now >= deadline) break;
            until.tv_sec = (time_t)deadline;
            until.tv_nsec = (long)((deadline - (double)until.tv_sec) * 1e9);
            pthread_cond_timedwait(&OGCoreResolverChanged, &OGCoreResolverLock, &until);
        }
        if (job->finished) {
            status = job->status;
            count = OGCoreResolverCopy(job->addresses, job->count, addresses, capacity);
        }
        if (--job->references == 0) free(job);
    }
    if (!count) {
        entry = OGCoreResolverFind(host, 0);
        if (entry && entry->count && OGCoreSocketNow() - entry->resolvedAt < OGCoreResolverStaleSeconds)
            count = OGCoreResolverCopy(entry->addresses, entry->count, addresses, capacity);
    }
    pthread_mutex_unlock(&OGCoreResolverLock);
    if (!count) {
        if (failure) {
#ifdef EAI_NODATA
            if (status == EAI_NONAME || status == EAI_NODATA) *failure = OGCoreConnectNoAddress;
#else
            if (status == EAI_NONAME) *failure = OGCoreConnectNoAddress;
#endif
            else if (status == EAI_AGAIN) *failure = OGCoreConnectResolveTimedOut;
            else *failure = OGCoreConnectResolveFailed;
        }
        return 0;
    }
    for (int i = 0; i < count; i++) OGCoreSocketSetPort(&addresses[i], port);
    return count;
}

int OGCoreSocketPreferredFamily(const char *host)
{
    OGCoreResolverEntry *entry;
    int family = 0;
    if (!host || !*host) return 0;
    pthread_mutex_lock(&OGCoreResolverLock);
    entry = OGCoreResolverFind(host, 0);
    if (entry) family = entry->family;
    pthread_mutex_unlock(&OGCoreResolverLock);
    return family;
}

void OGCoreSocketRememberFamily(const char *host, int family)
{
    OGCoreResolverEntry *entry;
    if (!host || !*host || strlen(host) >= sizeof(entry->host) || (family != AF_INET && family != AF_INET6)) return;
    pthread_mutex_lock(&OGCoreResolverLock);
    entry = OGCoreResolverFind(host, 1);
    entry->family = family;
    pthread_mutex_unlock(&OGCoreResolverLock);
}

void OGCoreSocketOrderAddresses(OGCoreSocketAddress *addresses, int count, int firstFamily)
{
    OGCoreSocketAddress ordered[OGCoreSocketAddressLimit];
    int taken[OGCoreSocketAddressLimit] = {0}, filled = 0, family = firstFamily ? firstFamily : AF_INET6;
    if (count <= 1 || count > OGCoreSocketAddressLimit) return;
    while (filled < count) {
        int picked = -1;
        for (int i = 0; i < count && picked < 0; i++) if (!taken[i] && addresses[i].storage.ss_family == family) picked = i;
        for (int i = 0; i < count && picked < 0; i++) if (!taken[i]) picked = i;
        taken[picked] = 1;
        ordered[filled++] = addresses[picked];
        family = addresses[picked].storage.ss_family == AF_INET ? AF_INET6 : AF_INET;
    }
    memcpy(addresses, ordered, sizeof(ordered[0]) * (size_t)count);
}

static int OGCoreSocketSameHost(const OGCoreSocketAddress *a, const OGCoreSocketAddress *b)
{
    if (a->storage.ss_family != b->storage.ss_family) return 0;
    if (a->storage.ss_family == AF_INET)
        return memcmp(&((const struct sockaddr_in *)&a->storage)->sin_addr, &((const struct sockaddr_in *)&b->storage)->sin_addr, sizeof(struct in_addr)) == 0;
    if (a->storage.ss_family == AF_INET6)
        return memcmp(&((const struct sockaddr_in6 *)&a->storage)->sin6_addr, &((const struct sockaddr_in6 *)&b->storage)->sin6_addr, sizeof(struct in6_addr)) == 0;
    return 0;
}

static int OGCoreSocketSameEndpoint(const OGCoreSocketAddress *a, const OGCoreSocketAddress *b)
{
    if (!OGCoreSocketSameHost(a, b)) return 0;
    if (a->storage.ss_family == AF_INET)
        return ((const struct sockaddr_in *)&a->storage)->sin_port == ((const struct sockaddr_in *)&b->storage)->sin_port;
    return ((const struct sockaddr_in6 *)&a->storage)->sin6_port == ((const struct sockaddr_in6 *)&b->storage)->sin6_port;
}

static OGCoreCooldownEntry *OGCoreSocketCooldownFind(const OGCoreSocketAddress *address)
{
    for (int i = 0; i < OGCoreCooldownSize; i++)
        if (OGCoreCooldowns[i].failures && OGCoreSocketSameEndpoint(&OGCoreCooldowns[i].address, address)) return &OGCoreCooldowns[i];
    return NULL;
}

static void OGCoreSocketCool(const OGCoreSocketAddress *address)
{
    OGCoreCooldownEntry *entry;
    double now = OGCoreSocketNow(), delay = OGCoreCooldownBase;
    pthread_mutex_lock(&OGCoreResolverLock);
    entry = OGCoreSocketCooldownFind(address);
    if (!entry) {
        entry = &OGCoreCooldowns[0];
        for (int i = 1; i < OGCoreCooldownSize && entry->failures; i++)
            if (!OGCoreCooldowns[i].failures || OGCoreCooldowns[i].until < entry->until) entry = &OGCoreCooldowns[i];
        memset(entry, 0, sizeof(*entry));
        entry->address = *address;
    }
    entry->failures++;
    for (int i = 1; i < entry->failures && delay < OGCoreCooldownLimit; i++) delay *= 2.0;
    entry->until = now + (delay < OGCoreCooldownLimit ? delay : OGCoreCooldownLimit);
    pthread_mutex_unlock(&OGCoreResolverLock);
}

static void OGCoreSocketWarm(const OGCoreSocketAddress *address)
{
    OGCoreCooldownEntry *entry;
    pthread_mutex_lock(&OGCoreResolverLock);
    entry = OGCoreSocketCooldownFind(address);
    if (entry) memset(entry, 0, sizeof(*entry));
    pthread_mutex_unlock(&OGCoreResolverLock);
}

static void OGCoreSocketDeferCooling(OGCoreSocketAddress *addresses, int count)
{
    OGCoreSocketAddress ordered[OGCoreSocketAddressLimit];
    double until[OGCoreSocketAddressLimit], placed[OGCoreSocketAddressLimit];
    int filled = 0, cooling = 0;
    double now = OGCoreSocketNow();
    if (count <= 1 || count > OGCoreSocketAddressLimit) return;
    pthread_mutex_lock(&OGCoreResolverLock);
    for (int i = 0; i < count; i++) {
        OGCoreCooldownEntry *entry = OGCoreSocketCooldownFind(&addresses[i]);
        until[i] = entry && entry->until > now ? entry->until : 0;
    }
    pthread_mutex_unlock(&OGCoreResolverLock);
    for (int i = 0; i < count; i++) if (!until[i]) ordered[filled++] = addresses[i];
    for (int i = 0; i < count; i++) {
        int at;
        if (!until[i]) continue;
        at = filled + cooling;
        while (at > filled && until[i] < placed[at - 1]) {
            ordered[at] = ordered[at - 1];
            placed[at] = placed[at - 1];
            at--;
        }
        ordered[at] = addresses[i];
        placed[at] = until[i];
        cooling++;
    }
    memcpy(addresses, ordered, sizeof(ordered[0]) * (size_t)count);
}

static void OGCoreSocketPreferAddress(const char *host, OGCoreSocketAddress *addresses, int count)
{
    OGCoreResolverEntry *entry;
    OGCoreSocketAddress preferred;
    int found = -1;
    pthread_mutex_lock(&OGCoreResolverLock);
    entry = OGCoreResolverFind(host, 0);
    if (entry) preferred = entry->preferred;
    pthread_mutex_unlock(&OGCoreResolverLock);
    if (!entry || !preferred.length) return;
    for (int i = 0; i < count && found < 0; i++) if (OGCoreSocketSameHost(&addresses[i], &preferred)) found = i;
    if (found > 0) {
        OGCoreSocketAddress chosen = addresses[found];
        memmove(addresses + 1, addresses, sizeof(addresses[0]) * (size_t)found);
        addresses[0] = chosen;
    }
}

static void OGCoreSocketRememberAddress(const char *host, const OGCoreSocketAddress *address)
{
    OGCoreResolverEntry *entry;
    if (!host || !*host || strlen(host) >= sizeof(entry->host)) return;
    pthread_mutex_lock(&OGCoreResolverLock);
    entry = OGCoreResolverFind(host, 1);
    entry->family = address->storage.ss_family;
    entry->preferred = *address;
    pthread_mutex_unlock(&OGCoreResolverLock);
}

typedef struct {
    int fd;
    int flags;
    int family;
    double started;
    OGCoreSocketAddress address;
} OGCoreConnectAttempt;

static void OGCoreConnectNote(int error, OGCoreConnectFailure *reason, int *rank)
{
    OGCoreConnectFailure failure = OGCoreSocketFailureForError(error);
    if (OGCoreSocketFailureRank(failure) > *rank) {
        *reason = failure;
        *rank = OGCoreSocketFailureRank(failure);
    }
}

int OGCoreSocketConnect(const char *host, unsigned short port, double timeout, OGCoreConnectFailure *failure, int *elapsedMillis)
{
    return OGCoreSocketConnectCancellable(host, port, timeout, failure, elapsedMillis, NULL, NULL);
}

int OGCoreSocketConnectCancellable(const char *host, unsigned short port, double timeout, OGCoreConnectFailure *failure, int *elapsedMillis, int (*cancelled)(void *), void *context)
{
    OGCoreSocketAddress addresses[OGCoreSocketAddressLimit];
    OGCoreConnectAttempt attempts[OGCoreSocketAddressLimit];
    struct pollfd items[OGCoreSocketAddressLimit];
    OGCoreConnectFailure reason = OGCoreConnectTimedOut;
    double deadline = OGCoreSocketNow() + timeout, nextStart;
    int count, active = 0, next = 0, connected = -1, rank = 0, winner = -1;
    if (failure) *failure = OGCoreConnectOK;
    OGCoreSocketObserveNetwork();
    count = OGCoreSocketResolve(host, port, timeout, addresses, OGCoreSocketAddressLimit, failure);
    if (!count) return -1;
    OGCoreSocketOrderAddresses(addresses, count, OGCoreSocketPreferredFamily(host));
    OGCoreSocketPreferAddress(host, addresses, count);
    OGCoreSocketDeferCooling(addresses, count);
    nextStart = OGCoreSocketNow();
    while (connected < 0) {
        double now = OGCoreSocketNow(), wake;
        int ready;
        if (now >= deadline) break;
        if (next < count && (!active || now >= nextStart)) {
            OGCoreSocketAddress *address = &addresses[next++];
            int fd = socket(address->storage.ss_family, SOCK_STREAM, IPPROTO_TCP), flags, error, yes = 1;
            if (fd < 0) continue;
            flags = fcntl(fd, F_GETFL, 0);
            if (fd >= FD_SETSIZE || OGCoreSocketPrepare(fd) < 0 || flags < 0 || fcntl(fd, F_SETFL, flags | O_NONBLOCK) < 0) {
                close(fd);
                continue;
            }
            setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &yes, sizeof(yes));
            attempts[active].fd = fd;
            attempts[active].flags = flags;
            attempts[active].family = address->storage.ss_family;
            attempts[active].started = now;
            attempts[active].address = *address;
            error = connect(fd, (struct sockaddr *)&address->storage, address->length) == 0 ? 0 : errno;
            if (error == 0) {
                winner = active++;
                connected = fd;
                break;
            }
            if (error != EINPROGRESS && error != EINTR) {
                OGCoreConnectNote(error, &reason, &rank);
                OGCoreSocketCool(address);
                close(fd);
                continue;
            }
            active++;
            nextStart = now + OGCoreConnectStagger;
            continue;
        }
        if (!active) break;
        if (cancelled && cancelled(context)) break;
        wake = next < count && nextStart < deadline ? nextStart : deadline;
        for (int i = 0; i < active; i++) {
            items[i].fd = attempts[i].fd;
            items[i].events = POLLOUT;
            items[i].revents = 0;
        }
        if (cancelled && wake > now + 0.15) wake = now + 0.15;
        ready = poll(items, (nfds_t)active, wake > now ? (int)((wake - now) * 1000.0) + 1 : 0);
        if (ready < 0 && errno != EINTR) break;
        if (ready <= 0) continue;
        for (int i = active - 1; i >= 0; i--) {
            int error = 0;
            socklen_t length = sizeof(error);
            if (!items[i].revents) continue;
            if (getsockopt(attempts[i].fd, SOL_SOCKET, SO_ERROR, &error, &length) != 0) error = errno;
            if (error == 0 && !(items[i].revents & (POLLERR | POLLNVAL))) {
                winner = i;
                connected = attempts[i].fd;
                break;
            }
            OGCoreConnectNote(error ? error : ECONNREFUSED, &reason, &rank);
            OGCoreSocketCool(&attempts[i].address);
            close(attempts[i].fd);
            attempts[i] = attempts[active - 1];
            items[i] = items[active - 1];
            active--;
            nextStart = OGCoreSocketNow();
        }
    }
    for (int i = 0; i < active; i++) {
        if (i == winner) continue;
        if (connected < 0 && (!cancelled || !cancelled(context))) OGCoreSocketCool(&attempts[i].address);
        close(attempts[i].fd);
    }
    if (connected >= 0) {
        if (fcntl(connected, F_SETFL, attempts[winner].flags) < 0) {
            close(connected);
            if (failure) *failure = OGCoreConnectFailed;
            return -1;
        }
        if (elapsedMillis) {
            int elapsed = (int)((OGCoreSocketNow() - attempts[winner].started) * 1000.0 + 0.5);
            *elapsedMillis = elapsed > 0 ? elapsed : 1;
        }
        OGCoreSocketRememberAddress(host, &attempts[winner].address);
        OGCoreSocketWarm(&attempts[winner].address);
        return connected;
    }
    if (failure) *failure = reason;
    return -1;
}

static uint16_t OGCoreSocketChecksum(const uint8_t *bytes, size_t length)
{
    uint32_t sum = 0;
    size_t i;
    for (i = 0; i + 1 < length; i += 2) sum += (uint32_t)bytes[i] << 8 | bytes[i + 1];
    if (length & 1) sum += (uint32_t)bytes[length - 1] << 8;
    while (sum >> 16) sum = (sum & 0xffff) + (sum >> 16);
    return (uint16_t)~sum;
}

int OGCoreSocketEcho(const char *host, double timeout)
{
    OGCoreSocketAddress addresses[OGCoreSocketAddressLimit];
    uint8_t packet[24], reply[1500];
    double started, deadline = OGCoreSocketNow() + timeout;
    int fd, inet6, count, result = -1;
    uint16_t identifier, sequence, checksum;
    count = OGCoreSocketResolve(host, 0, timeout, addresses, OGCoreSocketAddressLimit, NULL);
    if (!count) return -1;
    OGCoreSocketOrderAddresses(addresses, count, OGCoreSocketPreferredFamily(host));
    inet6 = addresses[0].storage.ss_family == AF_INET6;
    fd = socket(addresses[0].storage.ss_family, SOCK_DGRAM, inet6 ? IPPROTO_ICMPV6 : IPPROTO_ICMP);
    if (fd < 0 || fd >= FD_SETSIZE) {
        if (fd >= 0) close(fd);
        return -1;
    }
    identifier = (uint16_t)arc4random();
    sequence = (uint16_t)arc4random();
    memset(packet, 0, sizeof(packet));
    packet[0] = inet6 ? 128 : 8;
    packet[4] = (uint8_t)(identifier >> 8);
    packet[5] = (uint8_t)identifier;
    packet[6] = (uint8_t)(sequence >> 8);
    packet[7] = (uint8_t)sequence;
    for (size_t i = 8; i < sizeof(packet); i++) packet[i] = (uint8_t)arc4random();
    checksum = OGCoreSocketChecksum(packet, sizeof(packet));
    packet[2] = (uint8_t)(checksum >> 8);
    packet[3] = (uint8_t)checksum;
    started = OGCoreSocketNow();
    if (sendto(fd, packet, sizeof(packet), 0, (struct sockaddr *)&addresses[0].storage, addresses[0].length) == (ssize_t)sizeof(packet)) {
        while (result < 0 && OGCoreSocketWait(fd, 0, deadline) > 0) {
            ssize_t received = recv(fd, reply, sizeof(reply), 0);
            size_t offset = 0;
            if (received < 0) {
                if (errno == EINTR || errno == EAGAIN) continue;
                break;
            }
            if (!inet6 && received >= 20 && (reply[0] >> 4) == 4) offset = (size_t)(reply[0] & 0x0f) * 4;
            if ((size_t)received < offset + sizeof(packet)) continue;
            if (reply[offset] != (inet6 ? 129 : 0) || reply[offset + 6] != packet[6] || reply[offset + 7] != packet[7] ||
                memcmp(reply + offset + 8, packet + 8, sizeof(packet) - 8) != 0) continue;
            result = (int)((OGCoreSocketNow() - started) * 1000.0 + 0.5);
            if (result < 1) result = 1;
        }
    }
    close(fd);
    return result;
}
