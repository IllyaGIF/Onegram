#ifndef ONEGRAM_ARMV6
#include "OGDnstt.h"
#include "OGCoreSocket.h"
#include "OGCoreStream.h"
#include "OGCoreSupport.h"
#include "OGMeek.h"
#include "OGTurbo.h"
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <poll.h>
#include <pthread.h>
#include <resolv.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/socket.h>
#include <unistd.h>

#ifdef MSG_NOSIGNAL
#define OG_DNSTT_SEND_FLAGS (MSG_DONTWAIT | MSG_NOSIGNAL)
#else
#define OG_DNSTT_SEND_FLAGS MSG_DONTWAIT
#endif

enum {
    OGDnsttWorkers = 32,
    OGDnsttProbeWorkers = 2,
    OGDnsttQueueLimit = 128,
    OGDnsttPacketLimit = 224,
    OGDnsttWindow = 128,
    OGDnsttPollInitial = 500,
    OGDnsttPollMaximum = 10000,
    OGDnsttPollLimit = 16,
    OGDnsttPadding = 3,
    OGDnsttPollPadding = 8,
    OGDnsttIdleMilliseconds = 120000,
    OGDnsttProbeMilliseconds = 20000,
    OGDnsttMessageLimit = 4096,
    OGDnsttSocketBuffer = 262144
};

typedef struct {
    const OGDnsttTarget *target;
    uint8_t domain[256];
    size_t domainLength;
    int mtu;
    uint8_t clientID[8];
    int link;
    int worker;
    pthread_t threads[OGDnsttWorkers];
    int threadCount;
    pthread_mutex_t mutex;
    int stopping;
    char host[256];
    char path[512];
    uint16_t port;
    uint8_t packets[OGDnsttQueueLimit][OGDnsttPacketLimit];
    uint8_t lengths[OGDnsttQueueLimit];
    int head;
    int count;
    OGTurbo *turbo;
} OGDnsttSession;

static int OGDnsttStopped(void *context)
{
    OGDnsttSession *session = context;
    pthread_mutex_lock(&session->mutex);
    int stopping = session->stopping;
    pthread_mutex_unlock(&session->mutex);
    return stopping || (session->target->cancelled && session->target->cancelled(session->target->context));
}

static int OGDnsttParseDomain(OGDnsttSession *session, const char *domain)
{
    size_t length = 0;
    const char *cursor = domain;
    while (cursor && *cursor) {
        const char *dot = strchr(cursor, '.');
        size_t label = dot ? (size_t)(dot - cursor) : strlen(cursor);
        if (!label || label > 63 || length + label + 2 > sizeof(session->domain)) return 0;
        session->domain[length++] = (uint8_t)label;
        memcpy(session->domain + length, cursor, label);
        length += label;
        cursor = dot ? dot + 1 : NULL;
    }
    if (!length) return 0;
    session->domain[length++] = 0;
    session->domainLength = length;
    int capacity = 255 - (int)length;
    capacity = capacity * 63 / 64;
    capacity = capacity * 5 / 8;
    session->mtu = capacity - 8 - 1 - OGDnsttPadding - 1;
    return session->mtu >= 80;
}

static int OGDnsttSplitHost(const char *text, uint16_t fallback, char *host, size_t capacity, uint16_t *port)
{
    const char *begin = text, *end;
    *port = fallback;
    if (*begin == '[') {
        ++begin;
        end = strchr(begin, ']');
        if (!end) return 0;
        if (end[1] == ':') {
            long value = strtol(end + 2, NULL, 10);
            if (value <= 0 || value > 65535) return 0;
            *port = (uint16_t)value;
        } else if (end[1]) {
            return 0;
        }
    } else {
        end = strrchr(begin, ':');
        if (end && strchr(begin, ':') == end) {
            long value = strtol(end + 1, NULL, 10);
            if (value <= 0 || value > 65535) return 0;
            *port = (uint16_t)value;
        } else {
            end = begin + strlen(begin);
        }
    }
    size_t length = (size_t)(end - begin);
    if (!length || length >= capacity) return 0;
    memcpy(host, begin, length);
    host[length] = 0;
    return 1;
}

static int OGDnsttParseURL(OGDnsttSession *session, const char *url)
{
    static const char scheme[] = "https://";
    if (!url || strncasecmp(url, scheme, sizeof(scheme) - 1)) return 0;
    const char *authority = url + sizeof(scheme) - 1;
    const char *slash = strchr(authority, '/');
    size_t length = slash ? (size_t)(slash - authority) : strlen(authority);
    char text[300];
    if (!length || length >= sizeof(text)) return 0;
    memcpy(text, authority, length);
    text[length] = 0;
    const char *path = slash ? slash : "/";
    if (strlen(path) >= sizeof(session->path)) return 0;
    strcpy(session->path, path);
    return OGDnsttSplitHost(text, 443, session->host, sizeof(session->host), &session->port);
}

static size_t OGDnsttBase32(const uint8_t *bytes, size_t length, char *out)
{
    static const char alphabet[] = "abcdefghijklmnopqrstuvwxyz234567";
    size_t written = 0;
    uint32_t buffer = 0;
    int bits = 0;
    for (size_t i = 0; i < length; ++i) {
        buffer = (buffer << 8) | bytes[i];
        bits += 8;
        while (bits >= 5) {
            out[written++] = alphabet[(buffer >> (bits - 5)) & 31];
            bits -= 5;
        }
    }
    if (bits > 0) out[written++] = alphabet[(buffer << (5 - bits)) & 31];
    return written;
}

static size_t OGDnsttQuery(OGDnsttSession *session, const uint8_t *packet, size_t length, uint8_t *out)
{
    uint8_t decoded[8 + 1 + OGDnsttPollPadding + 1 + OGDnsttPacketLimit];
    char encoded[sizeof(decoded) * 8 / 5 + 2];
    size_t size = 0;
    int padding = length ? OGDnsttPadding : OGDnsttPollPadding;
    memcpy(decoded, session->clientID, 8);
    size = 8;
    decoded[size++] = (uint8_t)(224 + padding);
    arc4random_buf(decoded + size, (size_t)padding);
    size += (size_t)padding;
    if (length) {
        decoded[size++] = (uint8_t)length;
        memcpy(decoded + size, packet, length);
        size += length;
    }
    size_t characters = OGDnsttBase32(decoded, size, encoded);
    size_t offset = 0;
    uint16_t identifier = (uint16_t)arc4random();
    uint8_t header[12] = {(uint8_t)(identifier >> 8), (uint8_t)identifier, 0x01, 0x00, 0, 1, 0, 0, 0, 0, 0, 1};
    memcpy(out, header, sizeof(header));
    offset = sizeof(header);
    size_t name = 0;
    for (size_t i = 0; i < characters; i += 63) {
        size_t label = characters - i < 63 ? characters - i : 63;
        out[offset++] = (uint8_t)label;
        memcpy(out + offset, encoded + i, label);
        offset += label;
        name += label + 1;
    }
    if (name + session->domainLength > 255) return 0;
    memcpy(out + offset, session->domain, session->domainLength);
    offset += session->domainLength;
    static const uint8_t question[4] = {0, 16, 0, 1};
    static const uint8_t additional[11] = {0, 0, 41, 0x10, 0x00, 0, 0, 0, 0, 0, 0};
    memcpy(out + offset, question, sizeof(question));
    offset += sizeof(question);
    memcpy(out + offset, additional, sizeof(additional));
    offset += sizeof(additional);
    return offset;
}

static int OGDnsttName(const uint8_t *message, size_t length, size_t *offset, uint8_t *name, size_t *nameLength)
{
    size_t position = *offset, written = 0;
    int jumped = 0, hops = 0;
    for (;;) {
        if (position >= length) return 0;
        uint8_t label = message[position];
        if ((label & 0xC0) == 0xC0) {
            if (position + 1 >= length || ++hops > 32) return 0;
            if (!jumped) *offset = position + 2;
            jumped = 1;
            position = ((size_t)(label & 0x3F) << 8) | message[position + 1];
            continue;
        }
        if (label & 0xC0) return 0;
        if (written + label + 1 > 255 || position + 1 + label > length) return 0;
        name[written++] = label;
        memcpy(name + written, message + position + 1, label);
        written += label;
        position += 1 + (size_t)label;
        if (!label) break;
    }
    if (!jumped) *offset = position;
    *nameLength = written;
    return 1;
}

static int OGDnsttSuffix(const OGDnsttSession *session, const uint8_t *name, size_t length)
{
    size_t position = 0;
    while (position < length) {
        if (length - position == session->domainLength) {
            for (size_t i = 0; i < length - position; ++i) {
                uint8_t a = name[position + i], b = session->domain[i];
                if (a >= 'A' && a <= 'Z') a = (uint8_t)(a + 32);
                if (b >= 'A' && b <= 'Z') b = (uint8_t)(b + 32);
                if (a != b) return 0;
            }
            return 1;
        }
        if (!name[position]) return 0;
        position += 1 + (size_t)name[position];
    }
    return 0;
}

static int OGDnsttResponse(OGDnsttSession *session, const uint8_t *message, size_t length)
{
    if (length < 12) return -1;
    uint16_t flags = (uint16_t)((message[2] << 8) | message[3]);
    if (!(flags & 0x8000) || (flags & 0x000F)) return -1;
    unsigned questions = ((unsigned)message[4] << 8) | message[5];
    unsigned answers = ((unsigned)message[6] << 8) | message[7];
    if (answers != 1) return -1;
    size_t offset = 12;
    uint8_t name[256];
    size_t nameLength;
    for (unsigned i = 0; i < questions; ++i) {
        if (!OGDnsttName(message, length, &offset, name, &nameLength) || offset + 4 > length) return -1;
        offset += 4;
    }
    if (!OGDnsttName(message, length, &offset, name, &nameLength) || offset + 10 > length) return -1;
    if (!OGDnsttSuffix(session, name, nameLength)) return -1;
    unsigned type = ((unsigned)message[offset] << 8) | message[offset + 1];
    size_t dataLength = ((size_t)message[offset + 8] << 8) | message[offset + 9];
    offset += 10;
    if (type != 16 || offset + dataLength > length || !dataLength) return -1;
    uint8_t payload[OGDnsttMessageLimit];
    size_t payloadLength = 0;
    const uint8_t *data = message + offset;
    size_t position = 0;
    while (position < dataLength) {
        size_t piece = data[position++];
        if (position + piece > dataLength || payloadLength + piece > sizeof(payload)) return -1;
        memcpy(payload + payloadLength, data + position, piece);
        payloadLength += piece;
        position += piece;
    }
    int packets = 0;
    position = 0;
    while (position + 2 <= payloadLength) {
        size_t size = ((size_t)payload[position] << 8) | payload[position + 1];
        position += 2;
        if (position + size > payloadLength) break;
        OGTurboInput(session->turbo, payload + position, size);
        position += size;
        ++packets;
    }
    return packets;
}

static void OGDnsttOutput(const uint8_t *packet, size_t length, void *context)
{
    OGDnsttSession *session = context;
    if (session->count == OGDnsttQueueLimit || length >= OGDnsttPacketLimit) return;
    int index = (session->head + session->count) % OGDnsttQueueLimit;
    memcpy(session->packets[index], packet, length);
    session->lengths[index] = (uint8_t)length;
    ++session->count;
}

static int OGDnsttSend(OGDnsttSession *session, const uint8_t *packet, size_t length)
{
    uint8_t query[512];
    size_t size = OGDnsttQuery(session, packet, length, query);
    if (!size) return -1;
    for (;;) {
        ssize_t sent = send(session->link, query, size, OG_DNSTT_SEND_FLAGS);
        if (sent < 0 && errno == EINTR) continue;
        if (sent < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == ENOBUFS)) return 0;
        return sent == (ssize_t)size ? 1 : -1;
    }
}

static void *OGDnsttHTTPSWorker(void *context)
{
    OGDnsttSession *session = context;
    OGMeekTarget target = {session->host, session->path, session->host, session->port, session->target->trust, OGDnsttStopped, session};
    OGMeekClient *client = OGMeekClientCreate(&target);
    uint8_t query[OGDnsttMessageLimit];
    uint8_t response[OGDnsttMessageLimit * 4];
    while (client && !OGDnsttStopped(session)) {
        struct pollfd item = {session->worker, POLLIN, 0};
        int ready = poll(&item, 1, 200);
        if (ready < 0 && errno != EINTR) break;
        if (ready <= 0) continue;
        ssize_t received = recv(session->worker, query, sizeof(query), MSG_DONTWAIT);
        if (received <= 0) continue;
        size_t length = 0;
        if (OGMeekClientPost(client, "Content-Type: application/dns-message\r\nAccept: application/dns-message\r\n",
                             query, (size_t)received, response, sizeof(response), &length) && length)
            send(session->worker, response, length, OG_DNSTT_SEND_FLAGS);
    }
    OGMeekClientDestroy(client);
    return NULL;
}

static OGCoreTLS *OGDnsttTLSConnect(OGDnsttSession *session, int *fd)
{
    static const char *const protocols[] = {"dot"};
    *fd = OGCoreSocketConnectCancellable(session->host, session->port, 12, NULL, NULL, OGDnsttStopped, session);
    if (*fd < 0) return NULL;
    OGCoreTLSOptions options;
    OGCoreTLSReport report;
    memset(&options, 0, sizeof(options));
    options.serverName = session->host;
    options.names = protocols;
    options.nameCount = 1;
    options.trust = session->target->trust;
    options.timeoutSeconds = 15;
    options.cancelled = OGDnsttStopped;
    options.cancelContext = session;
    OGCoreTLS *tls = OGCoreTLSConnect(*fd, &options, &report);
    if (!tls || !report.verified) {
        OGCoreTLSClose(tls);
        close(*fd);
        *fd = -1;
        return NULL;
    }
    return tls;
}

static void *OGDnsttTLSWorker(void *context)
{
    OGDnsttSession *session = context;
    uint8_t buffer[OGDnsttMessageLimit * 4];
    uint8_t query[2 + OGDnsttMessageLimit];
    while (!OGDnsttStopped(session)) {
        int fd = -1;
        OGCoreTLS *tls = OGDnsttTLSConnect(session, &fd);
        if (!tls) {
            for (int i = 0; i < 10 && !OGDnsttStopped(session); ++i) poll(NULL, 0, 100);
            continue;
        }
        size_t filled = 0;
        while (!OGDnsttStopped(session)) {
            struct pollfd items[2] = {{session->worker, POLLIN, 0}, {fd, POLLIN, 0}};
            int ready = OGCoreTLSPending(tls) ? 1 : poll(items, 2, 200);
            if (ready < 0 && errno != EINTR) break;
            if (ready <= 0) continue;
            if (items[0].revents & POLLIN) {
                ssize_t received = recv(session->worker, query + 2, sizeof(query) - 2, MSG_DONTWAIT);
                if (received > 0) {
                    query[0] = (uint8_t)(received >> 8);
                    query[1] = (uint8_t)received;
                    if (!OGCoreTLSWrite(tls, query, (size_t)received + 2)) break;
                }
            }
            if (!(items[1].revents & (POLLIN | POLLHUP | POLLERR)) && !OGCoreTLSPending(tls)) continue;
            ssize_t received = OGCoreTLSRead(tls, buffer + filled, sizeof(buffer) - filled);
            if (received == OGCoreStreamAgain) continue;
            if (received <= 0) break;
            filled += (size_t)received;
            size_t position = 0;
            while (filled - position >= 2) {
                size_t size = ((size_t)buffer[position] << 8) | buffer[position + 1];
                if (filled - position < 2 + size) break;
                send(session->worker, buffer + position + 2, size, OG_DNSTT_SEND_FLAGS);
                position += 2 + size;
            }
            memmove(buffer, buffer + position, filled - position);
            filled -= position;
            if (filled == sizeof(buffer)) break;
        }
        OGCoreTLSClose(tls);
        close(fd);
    }
    return NULL;
}

static void OGDnsttBuffers(int fd)
{
    int size = OGDnsttSocketBuffer;
    setsockopt(fd, SOL_SOCKET, SO_SNDBUF, &size, sizeof(size));
    setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &size, sizeof(size));
    int flags = fcntl(fd, F_GETFL, 0);
    if (flags >= 0) fcntl(fd, F_SETFL, flags | O_NONBLOCK);
    OGCoreSocketPrepare(fd);
}

static int OGDnsttOpenUDP(OGDnsttSession *session)
{
    char host[256];
    uint16_t port;
    if (!OGDnsttSplitHost(session->target->resolver, 53, host, sizeof(host), &port)) return 0;
    OGCoreSocketAddress addresses[OGCoreSocketAddressLimit];
    OGCoreConnectFailure failure;
    int count = OGCoreSocketResolve(host, port, 5.0, addresses, OGCoreSocketAddressLimit, &failure);
    for (int i = 0; i < count; ++i) {
        int fd = socket(addresses[i].storage.ss_family, SOCK_DGRAM, 0);
        if (fd < 0) continue;
        if (!connect(fd, (struct sockaddr *)&addresses[i].storage, addresses[i].length)) {
            OGDnsttBuffers(fd);
            session->link = fd;
            return 1;
        }
        close(fd);
    }
    return 0;
}

static int OGDnsttOpen(OGDnsttSession *session, int workers)
{
    const OGDnsttTarget *target = session->target;
    if (target->kind == OGDnsttResolverUDP) return OGDnsttOpenUDP(session);
    if (target->kind == OGDnsttResolverHTTPS) {
        if (!OGDnsttParseURL(session, target->resolver)) return 0;
    } else if (!OGDnsttSplitHost(target->resolver, 853, session->host, sizeof(session->host), &session->port)) {
        return 0;
    }
    int pair[2];
    if (socketpair(AF_UNIX, SOCK_DGRAM, 0, pair)) return 0;
    OGDnsttBuffers(pair[0]);
    OGDnsttBuffers(pair[1]);
    session->link = pair[0];
    session->worker = pair[1];
    void *(*routine)(void *) = target->kind == OGDnsttResolverHTTPS ? OGDnsttHTTPSWorker : OGDnsttTLSWorker;
    if (target->kind != OGDnsttResolverHTTPS) workers = 1;
    for (int i = 0; i < workers; ++i) {
        if (pthread_create(&session->threads[session->threadCount], NULL, routine, session)) break;
        ++session->threadCount;
    }
    return session->threadCount > 0;
}

static int OGDnsttStart(OGDnsttSession *session, const OGDnsttTarget *target, int workers)
{
    memset(session, 0, sizeof(*session));
    session->target = target;
    session->link = -1;
    session->worker = -1;
    pthread_mutex_init(&session->mutex, NULL);
    if (!target->publicKey || !target->resolver || !OGDnsttParseDomain(session, target->domain)) return 0;
    arc4random_buf(session->clientID, sizeof(session->clientID));
    session->turbo = OGTurboCreate(session->mtu, OGDnsttWindow, target->publicKey, OGDnsttOutput, session);
    return session->turbo && OGDnsttOpen(session, workers);
}

static void OGDnsttFinish(OGDnsttSession *session)
{
    pthread_mutex_lock(&session->mutex);
    session->stopping = 1;
    pthread_mutex_unlock(&session->mutex);
    for (int i = 0; i < session->threadCount; ++i) pthread_join(session->threads[i], NULL);
    if (session->link >= 0) close(session->link);
    if (session->worker >= 0) close(session->worker);
    OGTurboDestroy(session->turbo);
    pthread_mutex_destroy(&session->mutex);
}

static int OGDnsttRun(OGDnsttSession *session, int local)
{
    uint32_t now = OGTurboClock();
    uint32_t lastResponse = now, started = now;
    uint32_t pollDelay = OGDnsttPollInitial, nextPoll = now;
    int pendingPolls = 0, delivered = 0;
    uint8_t message[OGDnsttMessageLimit];
    while (!OGDnsttStopped(session)) {
        int wait = 100;
        if (!OGTurboUpdate(session->turbo, &wait)) break;
        now = OGTurboClock();
        if (local < 0 && OGTurboReady(session->turbo)) return 1;
        if (local < 0 && now - started > OGDnsttProbeMilliseconds) break;
        int sent = 0, blocked = 0;
        while (session->count) {
            int result = OGDnsttSend(session, session->packets[session->head], session->lengths[session->head]);
            if (result < 0) return delivered;
            if (!result) {
                blocked = 1;
                break;
            }
            session->head = (session->head + 1) % OGDnsttQueueLimit;
            --session->count;
            sent = 1;
        }
        if (sent && pendingPolls) --pendingPolls;
        if (!sent && !blocked && (pendingPolls || (int32_t)(now - nextPoll) >= 0)) {
            int result = OGDnsttSend(session, NULL, 0);
            if (result < 0) return delivered;
            if (result) {
                if (pendingPolls) {
                    --pendingPolls;
                    pollDelay = OGDnsttPollInitial;
                } else {
                    pollDelay = pollDelay * 2 > OGDnsttPollMaximum ? OGDnsttPollMaximum : pollDelay * 2;
                }
                nextPoll = now + pollDelay;
            }
        } else if (sent) {
            pollDelay = OGDnsttPollInitial;
            nextPoll = now + pollDelay;
        }
        int untilPoll = (int)(nextPoll - now);
        if (pendingPolls) untilPoll = 0;
        if (untilPoll < wait) wait = untilPoll < 0 ? 0 : untilPoll;
        struct pollfd items[2] = {{session->link, (short)(POLLIN | (blocked ? POLLOUT : 0)), 0},
                                  {local, local >= 0 ? OGTurboLocalEvents(session->turbo) : 0, 0}};
        int ready = poll(items, local >= 0 ? 2 : 1, wait);
        if (ready < 0 && errno != EINTR) break;
        if (ready > 0 && (items[0].revents & (POLLERR | POLLNVAL))) break;
        if (ready > 0 && (items[0].revents & POLLIN)) {
            for (;;) {
                ssize_t received = recv(session->link, message, sizeof(message), MSG_DONTWAIT);
                if (received < 0 && errno == EINTR) continue;
                if (received <= 0) break;
                int packets = OGDnsttResponse(session, message, (size_t)received);
                if (packets < 0) continue;
                lastResponse = OGTurboClock();
                if (packets) {
                    delivered = 1;
                    if (pendingPolls < OGDnsttPollLimit) ++pendingPolls;
                }
            }
        }
        if (local >= 0 && !OGTurboPump(session->turbo, local, ready > 0 ? items[1].revents : 0)) break;
        if (OGTurboClock() - lastResponse > OGDnsttIdleMilliseconds) break;
    }
    return local < 0 ? 0 : delivered;
}

int OGDnsttRelay(int local, const OGDnsttTarget *target)
{
    OGDnsttSession session;
    if (local < 0 || !target) return 0;
    int result = OGDnsttStart(&session, target, OGDnsttWorkers) ? OGDnsttRun(&session, local) : 0;
    OGDnsttFinish(&session);
    return result;
}

int OGDnsttProbe(const OGDnsttTarget *target)
{
    OGDnsttSession session;
    if (!target) return 0;
    int result = OGDnsttStart(&session, target, OGDnsttProbeWorkers) ? OGDnsttRun(&session, -1) : 0;
    OGDnsttFinish(&session);
    return result;
}

static int OGDnsttFormatResolver(const struct sockaddr *address, char *out, size_t capacity)
{
    char text[INET6_ADDRSTRLEN];
    if (address->sa_family == AF_INET) {
        const struct sockaddr_in *v4 = (const struct sockaddr_in *)address;
        if ((ntohl(v4->sin_addr.s_addr) >> 24) == 127 || !v4->sin_addr.s_addr ||
            !inet_ntop(AF_INET, &v4->sin_addr, text, sizeof(text))) return 0;
        return snprintf(out, capacity, "%s:%u", text, v4->sin_port ? ntohs(v4->sin_port) : 53) < (int)capacity;
    }
    if (address->sa_family == AF_INET6) {
        const struct sockaddr_in6 *v6 = (const struct sockaddr_in6 *)address;
        if (IN6_IS_ADDR_LOOPBACK(&v6->sin6_addr) || IN6_IS_ADDR_UNSPECIFIED(&v6->sin6_addr) ||
            IN6_IS_ADDR_LINKLOCAL(&v6->sin6_addr) || !inet_ntop(AF_INET6, &v6->sin6_addr, text, sizeof(text))) return 0;
        return snprintf(out, capacity, "[%s]:%u", text, v6->sin6_port ? ntohs(v6->sin6_port) : 53) < (int)capacity;
    }
    return 0;
}

int OGDnsttSystemResolvers(char resolvers[][64], int capacity)
{
    struct __res_state state;
    int count = 0;
    memset(&state, 0, sizeof(state));
    if (res_ninit(&state)) return 0;
#ifdef __APPLE__
    union res_sockaddr_union servers[MAXNS];
    int found = res_getservers(&state, servers, MAXNS);
    for (int i = 0; i < found && count < capacity; ++i)
        if (OGDnsttFormatResolver((const struct sockaddr *)&servers[i], resolvers[count], sizeof(resolvers[0]))) ++count;
    res_ndestroy(&state);
#else
    for (int i = 0; i < state.nscount && i < MAXNS && count < capacity; ++i)
        if (OGDnsttFormatResolver((const struct sockaddr *)&state.nsaddr_list[i], resolvers[count], sizeof(resolvers[0]))) ++count;
    res_nclose(&state);
#endif
    return count;
}
#endif
