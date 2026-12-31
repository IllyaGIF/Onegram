#include "OGTuic.h"
#include "OGCoreQUIC.h"
#include "OGCoreQUICTLS.h"
#include "OGCoreSocket.h"
#include "monocypher.h"

#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>
#ifdef __APPLE__
#include <mach/mach_time.h>
#endif

enum {
    OGTuicVersion = 5,
    OGTuicCommandAuthenticate = 0,
    OGTuicCommandConnect = 1,
    OGTuicCommandPacket = 2,
    OGTuicCommandDissociate = 3,
    OGTuicCommandHeartbeat = 4
};

enum {
    OGTuicAddressDomain = 0,
    OGTuicAddressIPv4 = 1,
    OGTuicAddressIPv6 = 2,
    OGTuicAddressNone = 0xff
};

enum {
    OGTuicAddressLimit = 1 + 1 + 255 + 2,
    OGTuicPacketHeader = 10,
    OGTuicMessageLimit = 65535,
    OGTuicCommandLimit = OGTuicPacketHeader + OGTuicAddressLimit + OGTuicMessageLimit,
    OGTuicBufferLimit = 256 * 1024,
    OGTuicOutgoingLimit = 512,
    OGTuicOutgoingBytes = 1024 * 1024,
    OGTuicFragmentGroups = 16,
    OGTuicFragmentLimit = 255,
    OGTuicSocketBuffer = 2 * 1024 * 1024,
    OGTuicDatagramBuffer = 256 * 1024,
    OGTuicPeerStreamLimit = 256,
    OGTuicUplinkLimit = 256
};

static const uint64_t OGTuicHandshakeTimeout = 10000;
static const uint64_t OGTuicTransportIdleTimeout = 30000;
static const uint64_t OGTuicKeepAliveInterval = 10000;
static const uint64_t OGTuicHeartbeatInterval = 10000;
static const uint64_t OGTuicIdleTimeout = 120000;
static const uint64_t OGTuicOpenTimeout = 15000;
static const uint64_t OGTuicLingerTimeout = 120000;
static const uint64_t OGTuicFragmentTimeout = 10000;
static const uint64_t OGTuicDatagramTimeout = 500;
static const uint64_t OGTuicStreamTimeout = 5000;

struct OGTuicBridge {
    OGTuicClient *client;
    int fd;
    int64_t stream;
    size_t pollIndex;
    int result;
    int done;
    OGQUICBuffer pending;
    OGQUICBuffer toClient;
    int clientClosed;
    int streamFinished;
    int finQueued;
    int shutdownSent;
    int cancelled;
    uint64_t activity;
    struct OGTuicBridge *next;
};

struct OGTuicUDPSession {
    OGTuicClient *client;
    uint16_t id;
    int used;
    int callerFd;
    int loopFd;
    struct OGTuicUDPSession *next;
};

typedef struct OGTuicOutgoing {
    uint16_t session;
    uint16_t packet;
    uint64_t time;
    size_t addressLength;
    size_t length;
    struct OGTuicOutgoing *next;
    uint8_t address[OGTuicAddressLimit];
    uint8_t payload[1];
} OGTuicOutgoing;

typedef struct OGTuicDeparture {
    uint16_t session;
    struct OGTuicDeparture *next;
} OGTuicDeparture;

typedef struct OGTuicInbound {
    int64_t stream;
    int handled;
    OGQUICBuffer buffer;
    struct OGTuicInbound *next;
} OGTuicInbound;

typedef struct {
    uint16_t session;
    uint16_t packet;
    uint8_t count;
    uint8_t index;
    const uint8_t *address;
    size_t addressLength;
    const uint8_t *payload;
    size_t length;
} OGTuicPacket;

typedef struct {
    int used;
    uint16_t session;
    uint16_t packet;
    uint8_t count;
    uint8_t received;
    uint64_t time;
    size_t length;
    size_t addressLength;
    uint8_t address[OGTuicAddressLimit];
    OGQUICBuffer *parts;
    uint8_t present[OGTuicFragmentLimit];
} OGTuicFragments;

struct OGTuicClient {
    pthread_mutex_t lock;
    pthread_cond_t changed;
    int references;
    OGTuicOptions options;
    char *trustedCertificates;
    int socket;
    int wake[2];
    OGQUICConnection *quic;
    int alive;
    int closing;
    int answered;
    char failure[256];
    OGTuicBridge *bridges;
    OGTuicUDPSession *sessions;
    OGTuicOutgoing *outgoing;
    OGTuicOutgoing *outgoingTail;
    size_t outgoingCount;
    size_t outgoingBytes;
    OGTuicDeparture *departures;
    OGTuicInbound *inbound;
    OGTuicFragments fragments[OGTuicFragmentGroups];
    int64_t uplinks[OGTuicUplinkLimit];
    size_t uplinkCount;
    uint16_t nextSession;
    uint16_t nextPacket;
    uint64_t idleSince;
    uint64_t nextHeartbeat;
    struct sockaddr_storage address;
    uint8_t delivery[4 + OGTuicAddressLimit + OGTuicMessageLimit];
};

static uint64_t OGTuicNow(void)
{
#ifdef __APPLE__
    static mach_timebase_info_data_t info;
    if (!info.denom) mach_timebase_info(&info);
    return mach_absolute_time() / info.denom * info.numer / 1000000;
#else
    struct timeval now;
    gettimeofday(&now, NULL);
    return (uint64_t)now.tv_sec * 1000 + (uint64_t)now.tv_usec / 1000;
#endif
}

static void OGTuicGrowBuffer(int fd, int option, int size, int minimum)
{
    while (size >= minimum && setsockopt(fd, SOL_SOCKET, option, &size, sizeof(size)) != 0) size /= 2;
}

static uint16_t OGTuicRead16(const uint8_t *bytes)
{
    return (uint16_t)((bytes[0] << 8) | bytes[1]);
}

static void OGTuicWrite16(uint8_t *out, size_t value)
{
    out[0] = (uint8_t)(value >> 8);
    out[1] = (uint8_t)value;
}

static size_t OGTuicEncodeAddress(uint8_t out[OGTuicAddressLimit], const char *host, uint16_t port)
{
    size_t length = strlen(host), offset;
    if (inet_pton(AF_INET, host, out + 1) == 1) {
        out[0] = OGTuicAddressIPv4;
        offset = 5;
    } else if (inet_pton(AF_INET6, host, out + 1) == 1) {
        out[0] = OGTuicAddressIPv6;
        offset = 17;
    } else {
        if (!length || length > 255) return 0;
        out[0] = OGTuicAddressDomain;
        out[1] = (uint8_t)length;
        memcpy(out + 2, host, length);
        offset = 2 + length;
    }
    OGTuicWrite16(out + offset, port);
    return offset + 2;
}

static int OGTuicReadPacket(const uint8_t *bytes, size_t length, OGTuicPacket *packet)
{
    size_t size;
    if (length < 1) return 0;
    if (bytes[0] != OGTuicVersion) return -1;
    if (length < 2) return 0;
    if (bytes[1] != OGTuicCommandPacket) return -1;
    if (length <= OGTuicPacketHeader) return 0;
    packet->session = OGTuicRead16(bytes + 2);
    packet->packet = OGTuicRead16(bytes + 4);
    packet->count = bytes[6];
    packet->index = bytes[7];
    size = OGTuicRead16(bytes + 8);
    packet->address = bytes + OGTuicPacketHeader;
    switch (packet->address[0]) {
        case OGTuicAddressDomain:
            if (length <= OGTuicPacketHeader + 1) return 0;
            if (!packet->address[1]) return -1;
            packet->addressLength = 4 + (size_t)packet->address[1];
            break;
        case OGTuicAddressIPv4: packet->addressLength = 7; break;
        case OGTuicAddressIPv6: packet->addressLength = 19; break;
        case OGTuicAddressNone: packet->addressLength = 1; break;
        default: return -1;
    }
    if (!packet->count || packet->index >= packet->count) return -1;
    if (!packet->index && packet->address[0] == OGTuicAddressNone) return -1;
    if (length < OGTuicPacketHeader + packet->addressLength + size) return 0;
    packet->payload = packet->address + packet->addressLength;
    packet->length = size;
    return 1;
}

static size_t OGTuicWriteSOCKSHeader(uint8_t *out, const uint8_t *address, size_t length)
{
    static const uint8_t mapped[12] = {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff};
    const uint8_t *body = address + 1;
    size_t bodyLength = length - 1;
    out[0] = 0;
    out[1] = 0;
    out[2] = 0;
    out[3] = address[0] == OGTuicAddressIPv4 ? 1 : address[0] == OGTuicAddressIPv6 ? 4 : 3;
    if (address[0] == OGTuicAddressIPv6 && !memcmp(body, mapped, sizeof(mapped))) {
        out[3] = 1;
        body += sizeof(mapped);
        bodyLength -= sizeof(mapped);
    }
    memcpy(out + 4, body, bodyLength);
    return 4 + bodyLength;
}

static void OGTuicFlush(OGTuicClient *client)
{
    uint8_t packet[OGQUICDatagramLimit];
    size_t length;
    while ((length = OGQUICConnectionSend(client->quic, packet, sizeof(packet), OGTuicNow())) > 0) OGCoreSocketSend(client->socket, packet, length);
}

static void OGTuicReceive(OGTuicClient *client)
{
    uint8_t packet[2048];
    for (int burst = 0; burst < 256; burst++) {
        ssize_t length = recv(client->socket, packet, sizeof(packet), 0);
        if (length <= 0) return;
        OGQUICConnectionReceive(client->quic, packet, (size_t)length, OGTuicNow());
    }
}

static void OGTuicPump(OGTuicClient *client, int waitMilliseconds)
{
    struct pollfd item;
    uint64_t now, timeout;
    int wait = waitMilliseconds;
    OGTuicFlush(client);
    timeout = OGQUICConnectionTimeout(client->quic);
    now = OGTuicNow();
    if (timeout <= now) wait = 0;
    else if (timeout - now < (uint64_t)wait) wait = (int)(timeout - now);
    item.fd = client->socket;
    item.events = POLLIN;
    item.revents = 0;
    if (poll(&item, 1, wait) > 0) OGTuicReceive(client);
    if (OGQUICConnectionTimeout(client->quic) <= OGTuicNow()) OGQUICConnectionHandleTimeout(client->quic, OGTuicNow());
    OGTuicFlush(client);
}

static int OGTuicSendCommand(OGTuicClient *client, const uint8_t *header, size_t headerLength, const uint8_t *payload, size_t length)
{
    int64_t stream;
    if (client->uplinkCount == OGTuicUplinkLimit) {
        size_t kept = 0;
        for (size_t i = 0; i < client->uplinkCount; i++)
            if (OGQUICStreamExists(client->quic, client->uplinks[i])) client->uplinks[kept++] = client->uplinks[i];
        client->uplinkCount = kept;
        if (kept == OGTuicUplinkLimit) return 0;
    }
    stream = OGQUICStreamOpen(client->quic, 0);
    if (stream < 0) return 0;
    client->uplinks[client->uplinkCount++] = stream;
    if (OGQUICStreamWrite(client->quic, stream, header, headerLength, !length) != headerLength ||
        (length && OGQUICStreamWrite(client->quic, stream, payload, length, 1) != length)) OGQUICStreamReset(client->quic, stream, 0);
    return 1;
}

static int OGTuicAuthenticate(OGTuicClient *client)
{
    uint8_t command[2 + 16 + 32];
    int sent;
    command[0] = OGTuicVersion;
    command[1] = OGTuicCommandAuthenticate;
    memcpy(command + 2, client->options.uuid, 16);
    sent = OGQUICConnectionExportKeyingMaterial(client->quic, client->options.uuid, 16, (const uint8_t *)client->options.password,
                                                strlen(client->options.password), command + 18, 32) &&
        OGTuicSendCommand(client, command, sizeof(command), NULL, 0);
    crypto_wipe(command, sizeof(command));
    return sent;
}

static int OGTuicConnect(OGTuicClient *client, char *error, size_t errorCapacity)
{
    OGCoreSocketAddress addresses[OGCoreSocketAddressLimit];
    OGQUICOptions options;
    uint64_t deadline;
    int preferred, addressCount;
    addressCount = OGCoreSocketResolve(client->options.host, client->options.port, 5.0, addresses, OGCoreSocketAddressLimit, NULL);
    if (addressCount <= 0) {
        snprintf(error, errorCapacity, "не удалось найти адрес %s", client->options.host);
        return 0;
    }
    preferred = OGCoreSocketPreferredFamily(client->options.host);
    OGCoreSocketOrderAddresses(addresses, addressCount, preferred ? preferred : AF_INET);
    for (int i = 0; i < addressCount && client->socket < 0; i++) {
        int fd = socket(addresses[i].storage.ss_family, SOCK_DGRAM, IPPROTO_UDP);
        int flags;
        if (fd < 0) continue;
        flags = fcntl(fd, F_GETFL, 0);
        if (OGCoreSocketPrepare(fd) < 0 || flags < 0 || fcntl(fd, F_SETFL, flags | O_NONBLOCK) < 0 ||
            connect(fd, (struct sockaddr *)&addresses[i].storage, addresses[i].length) != 0) {
            close(fd);
            continue;
        }
        OGTuicGrowBuffer(fd, SO_RCVBUF, OGTuicSocketBuffer, 65536);
        OGTuicGrowBuffer(fd, SO_SNDBUF, OGTuicDatagramBuffer, 16384);
        client->address = addresses[i].storage;
        client->socket = fd;
    }
    if (client->socket < 0) {
        snprintf(error, errorCapacity, "не удалось открыть UDP-сокет");
        return 0;
    }
    memset(&options, 0, sizeof(options));
    options.serverName = client->options.serverName[0] ? client->options.serverName : client->options.host;
    options.omitServerName = client->options.hideServerName;
    options.alpn = client->options.protocols[0] ? client->options.protocols : "h3";
    options.insecure = client->options.insecure;
    options.pinnedCertificateHash = client->options.hasPin ? client->options.pin : NULL;
    options.rememberedCertificateHash = client->options.hasRememberedCertificate ? client->options.rememberedCertificate : NULL;
    options.trustedCertificates = client->trustedCertificates;
    options.idleTimeout = OGTuicTransportIdleTimeout;
    options.keepAliveInterval = OGTuicKeepAliveInterval;
    options.enableDatagrams = 1;
    options.peerStreamLimit = OGTuicPeerStreamLimit;
    client->quic = OGQUICConnectionCreate(&options, OGTuicNow());
    if (!client->quic) {
        snprintf(error, errorCapacity, "не удалось создать QUIC-соединение");
        return 0;
    }
    deadline = OGTuicNow() + OGTuicHandshakeTimeout;
    while (OGQUICConnectionState(client->quic) == OGQUICStateHandshaking && OGTuicNow() < deadline) OGTuicPump(client, 50);
    if (OGQUICConnectionState(client->quic) != OGQUICStateEstablished) {
        const char *reason = OGQUICConnectionError(client->quic);
        snprintf(error, errorCapacity, "%s", reason ? reason : "сервер не ответил на QUIC-рукопожатие");
        return 0;
    }
    OGCoreSocketRememberFamily(client->options.host, client->address.ss_family);
    if (!OGTuicAuthenticate(client)) {
        snprintf(error, errorCapacity, "не удалось отправить запрос авторизации");
        return 0;
    }
    OGTuicFlush(client);
    return 1;
}

static void OGTuicClearFragments(OGTuicFragments *group)
{
    for (int i = 0; group->parts && i < group->count; i++) OGQUICBufferFree(&group->parts[i]);
    free(group->parts);
    memset(group, 0, sizeof(*group));
}

static void OGTuicDestroy(OGTuicClient *client)
{
    while (client->outgoing) {
        OGTuicOutgoing *next = client->outgoing->next;
        free(client->outgoing);
        client->outgoing = next;
    }
    while (client->departures) {
        OGTuicDeparture *next = client->departures->next;
        free(client->departures);
        client->departures = next;
    }
    while (client->inbound) {
        OGTuicInbound *next = client->inbound->next;
        OGQUICBufferFree(&client->inbound->buffer);
        free(client->inbound);
        client->inbound = next;
    }
    for (int i = 0; i < OGTuicFragmentGroups; i++) OGTuicClearFragments(&client->fragments[i]);
    OGQUICConnectionDestroy(client->quic);
    if (client->socket >= 0) close(client->socket);
    if (client->wake[0] >= 0) close(client->wake[0]);
    if (client->wake[1] >= 0) close(client->wake[1]);
    free(client->trustedCertificates);
    pthread_cond_destroy(&client->changed);
    pthread_mutex_destroy(&client->lock);
    crypto_wipe(client, sizeof(*client));
    free(client);
}

void OGTuicClientRetain(OGTuicClient *client)
{
    pthread_mutex_lock(&client->lock);
    client->references++;
    pthread_mutex_unlock(&client->lock);
}

void OGTuicClientRelease(OGTuicClient *client)
{
    int references;
    if (!client) return;
    pthread_mutex_lock(&client->lock);
    references = --client->references;
    pthread_mutex_unlock(&client->lock);
    if (!references) OGTuicDestroy(client);
}

static void OGTuicWake(OGTuicClient *client)
{
    uint8_t byte = 1;
    if (write(client->wake[1], &byte, 1) < 0) {}
}

void OGTuicClientClose(OGTuicClient *client)
{
    pthread_mutex_lock(&client->lock);
    client->closing = 1;
    OGTuicWake(client);
    pthread_mutex_unlock(&client->lock);
}

int OGTuicClientAlive(OGTuicClient *client)
{
    int alive;
    pthread_mutex_lock(&client->lock);
    alive = client->alive && !client->closing;
    pthread_mutex_unlock(&client->lock);
    return alive;
}

int OGTuicClientFailure(OGTuicClient *client, char *out, size_t capacity)
{
    int failed;
    pthread_mutex_lock(&client->lock);
    failed = !client->alive && client->failure[0];
    if (failed) snprintf(out, capacity, "%s", client->failure);
    pthread_mutex_unlock(&client->lock);
    return failed;
}

static void OGTuicFinishBridge(OGTuicClient *client, OGTuicBridge *bridge)
{
    OGTuicBridge **link = &client->bridges;
    if (bridge->stream >= 0 && !(bridge->streamFinished && bridge->finQueued)) OGQUICStreamReset(client->quic, bridge->stream, 0);
    close(bridge->fd);
    bridge->fd = -1;
    while (*link && *link != bridge) link = &(*link)->next;
    if (*link) *link = bridge->next;
    OGQUICBufferFree(&bridge->pending);
    OGQUICBufferFree(&bridge->toClient);
    bridge->done = 1;
    pthread_cond_broadcast(&client->changed);
}

static void OGTuicServiceBridge(OGTuicClient *client, OGTuicBridge *bridge, short revents)
{
    uint8_t chunk[16384];
    if (bridge->cancelled) {
        OGTuicFinishBridge(client, bridge);
        return;
    }
    if (bridge->stream < 0) {
        bridge->stream = OGQUICStreamOpen(client->quic, 1);
        if (bridge->stream < 0) {
            if ((revents & (POLLHUP | POLLERR | POLLNVAL)) || OGTuicNow() - bridge->activity > OGTuicOpenTimeout) OGTuicFinishBridge(client, bridge);
            return;
        }
    }
    if ((revents & (POLLIN | POLLHUP | POLLERR)) && !bridge->clientClosed && bridge->pending.length < OGTuicBufferLimit) {
        ssize_t received = recv(bridge->fd, chunk, sizeof(chunk), 0);
        if (received > 0) {
            if (!OGQUICBufferAppend(&bridge->pending, chunk, (size_t)received)) {
                OGTuicFinishBridge(client, bridge);
                return;
            }
        } else if (received == 0 || (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR)) {
            bridge->clientClosed = 1;
            bridge->activity = OGTuicNow();
        }
    }
    if (bridge->pending.length)
        OGQUICBufferConsume(&bridge->pending, OGQUICStreamWrite(client->quic, bridge->stream, bridge->pending.data, bridge->pending.length, 0));
    if (bridge->clientClosed && !bridge->pending.length && !bridge->finQueued && OGQUICStreamExists(client->quic, bridge->stream)) {
        OGQUICStreamWrite(client->quic, bridge->stream, NULL, 0, 1);
        bridge->finQueued = 1;
    }
    while (bridge->toClient.length < OGTuicBufferLimit && !bridge->streamFinished) {
        int finished = 0;
        size_t length = OGQUICStreamRead(client->quic, bridge->stream, chunk, sizeof(chunk), &finished);
        if (finished) bridge->streamFinished = 1;
        if (!length) break;
        client->answered = 1;
        bridge->result = 1;
        bridge->activity = OGTuicNow();
        if (!OGQUICBufferAppend(&bridge->toClient, chunk, length)) {
            OGTuicFinishBridge(client, bridge);
            return;
        }
    }
    while (bridge->toClient.length) {
        ssize_t sent = OGCoreSocketSend(bridge->fd, bridge->toClient.data, bridge->toClient.length);
        if (sent > 0) {
            OGQUICBufferConsume(&bridge->toClient, (size_t)sent);
            continue;
        }
        if (sent < 0 && errno == EINTR) continue;
        if (sent < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) break;
        OGTuicFinishBridge(client, bridge);
        return;
    }
    if (bridge->streamFinished && !bridge->toClient.length && !bridge->shutdownSent) {
        shutdown(bridge->fd, SHUT_WR);
        bridge->shutdownSent = 1;
    }
    if ((bridge->shutdownSent && ((bridge->clientClosed && bridge->finQueued) || !OGQUICStreamExists(client->quic, bridge->stream))) ||
        (bridge->clientClosed && OGTuicNow() - bridge->activity > OGTuicLingerTimeout)) OGTuicFinishBridge(client, bridge);
}

static OGTuicUDPSession *OGTuicFindSession(OGTuicClient *client, uint16_t id)
{
    for (OGTuicUDPSession *session = client->sessions; session; session = session->next)
        if (session->id == id) return session;
    return NULL;
}

static void OGTuicAcceptPacket(OGTuicClient *client, const OGTuicPacket *packet)
{
    OGTuicUDPSession *session = OGTuicFindSession(client, packet->session);
    OGTuicFragments *group = NULL, *oldest = NULL;
    uint64_t now;
    size_t offset;
    client->answered = 1;
    if (!session) return;
    if (packet->count == 1) {
        offset = OGTuicWriteSOCKSHeader(client->delivery, packet->address, packet->addressLength);
        memcpy(client->delivery + offset, packet->payload, packet->length);
        send(session->loopFd, client->delivery, offset + packet->length, 0);
        return;
    }
    now = OGTuicNow();
    for (int i = 0; i < OGTuicFragmentGroups; i++) {
        OGTuicFragments *candidate = &client->fragments[i];
        if (candidate->used && now - candidate->time > OGTuicFragmentTimeout) OGTuicClearFragments(candidate);
        if (candidate->used && candidate->session == packet->session && candidate->packet == packet->packet) group = candidate;
        if (!oldest || (oldest->used && (!candidate->used || candidate->time < oldest->time))) oldest = candidate;
    }
    if (group && group->count != packet->count) return;
    if (!group) {
        group = oldest;
        OGTuicClearFragments(group);
        group->parts = calloc(packet->count, sizeof(OGQUICBuffer));
        if (!group->parts) return;
        group->used = 1;
        group->session = packet->session;
        group->packet = packet->packet;
        group->count = packet->count;
        group->time = now;
    }
    if (group->present[packet->index]) return;
    if (group->length + packet->length > OGTuicMessageLimit ||
        !OGQUICBufferAppend(&group->parts[packet->index], packet->payload, packet->length)) {
        OGTuicClearFragments(group);
        return;
    }
    if (!packet->index) {
        memcpy(group->address, packet->address, packet->addressLength);
        group->addressLength = packet->addressLength;
    }
    group->length += packet->length;
    group->present[packet->index] = 1;
    if (++group->received < group->count) return;
    offset = OGTuicWriteSOCKSHeader(client->delivery, group->address, group->addressLength);
    for (int i = 0; i < group->count; i++) {
        if (!group->parts[i].length) continue;
        memcpy(client->delivery + offset, group->parts[i].data, group->parts[i].length);
        offset += group->parts[i].length;
    }
    send(session->loopFd, client->delivery, offset, 0);
    OGTuicClearFragments(group);
}

static void OGTuicServiceInbound(OGTuicClient *client)
{
    uint8_t chunk[4096];
    int64_t peer;
    OGTuicInbound **link = &client->inbound;
    while ((peer = OGQUICStreamAccept(client->quic)) >= 0) {
        OGTuicInbound *inbound = calloc(1, sizeof(*inbound));
        if (!inbound) {
            OGQUICStreamReset(client->quic, peer, 0);
            continue;
        }
        inbound->stream = peer;
        inbound->handled = (peer & 2) == 0;
        inbound->next = client->inbound;
        client->inbound = inbound;
    }
    while (*link) {
        OGTuicInbound *inbound = *link;
        int finished = 0;
        size_t length;
        while ((length = OGQUICStreamRead(client->quic, inbound->stream, chunk, sizeof(chunk), &finished)) > 0) {
            OGTuicPacket packet;
            int parsed;
            if (inbound->handled) continue;
            if (inbound->buffer.length + length > OGTuicCommandLimit + sizeof(chunk) || !OGQUICBufferAppend(&inbound->buffer, chunk, length)) parsed = -1;
            else parsed = OGTuicReadPacket(inbound->buffer.data, inbound->buffer.length, &packet);
            if (parsed > 0) OGTuicAcceptPacket(client, &packet);
            if (parsed) {
                inbound->handled = 1;
                OGQUICBufferFree(&inbound->buffer);
            }
        }
        if (finished) {
            *link = inbound->next;
            OGQUICBufferFree(&inbound->buffer);
            free(inbound);
            continue;
        }
        link = &inbound->next;
    }
}

static size_t OGTuicWritePacketHeader(uint8_t *out, const OGTuicOutgoing *message, size_t count, size_t index, size_t length)
{
    out[0] = OGTuicVersion;
    out[1] = OGTuicCommandPacket;
    OGTuicWrite16(out + 2, message->session);
    OGTuicWrite16(out + 4, message->packet);
    out[6] = (uint8_t)count;
    out[7] = (uint8_t)index;
    OGTuicWrite16(out + 8, length);
    if (index) {
        out[OGTuicPacketHeader] = OGTuicAddressNone;
        return OGTuicPacketHeader + 1;
    }
    memcpy(out + OGTuicPacketHeader, message->address, message->addressLength);
    return OGTuicPacketHeader + message->addressLength;
}

static int OGTuicSendOutgoing(OGTuicClient *client)
{
    size_t maximum = OGQUICDatagramMaximum(client->quic);
    uint64_t now = OGTuicNow();
    int progress = 0;
    while (client->outgoing) {
        OGTuicOutgoing *message = client->outgoing;
        uint8_t datagram[OGQUICDatagramLimit];
        size_t firstHeader = OGTuicPacketHeader + message->addressLength, count = 1;
        int streams = client->options.streamDatagrams || maximum <= firstHeader || maximum > sizeof(datagram);
        int stale = now > message->time && now - message->time > (streams ? OGTuicStreamTimeout : OGTuicDatagramTimeout);
        if (!stale && !streams) {
            size_t first = maximum - firstHeader, rest = maximum - OGTuicPacketHeader - 1;
            if (message->length > first) count += (message->length - first + rest - 1) / rest;
            if (count <= OGTuicFragmentLimit && OGQUICDatagramRoom(client->quic) < count && OGQUICDatagramsQueued(client->quic)) return progress;
            if (count <= OGTuicFragmentLimit && OGQUICDatagramRoom(client->quic) >= count) {
                size_t sent = 0;
                for (size_t index = 0; index < count; index++) {
                    size_t room = index ? rest : first, part = message->length - sent < room ? message->length - sent : room;
                    size_t header = OGTuicWritePacketHeader(datagram, message, count, index, part);
                    memcpy(datagram + header, message->payload + sent, part);
                    OGQUICDatagramSend(client->quic, datagram, header + part);
                    sent += part;
                }
            }
        } else if (!stale) {
            size_t header = OGTuicWritePacketHeader(datagram, message, 1, 0, message->length);
            if (!OGTuicSendCommand(client, datagram, header, message->payload, message->length)) return progress;
        }
        client->outgoing = message->next;
        if (!client->outgoing) client->outgoingTail = NULL;
        client->outgoingCount--;
        client->outgoingBytes -= message->length;
        free(message);
        progress = 1;
    }
    return progress;
}

static void OGTuicSendDepartures(OGTuicClient *client)
{
    OGTuicDeparture **link = &client->departures;
    while (*link) {
        OGTuicDeparture *departure = *link;
        uint8_t command[4] = {OGTuicVersion, OGTuicCommandDissociate, (uint8_t)(departure->session >> 8), (uint8_t)departure->session};
        OGTuicOutgoing *message = client->outgoing;
        while (message && message->session != departure->session) message = message->next;
        if (message) {
            link = &departure->next;
            continue;
        }
        if (!OGTuicSendCommand(client, command, sizeof(command), NULL, 0)) return;
        *link = departure->next;
        free(departure);
    }
}

static void OGTuicSendHeartbeat(OGTuicClient *client, uint64_t now)
{
    static const uint8_t command[2] = {OGTuicVersion, OGTuicCommandHeartbeat};
    if ((!client->bridges && !client->sessions) || now < client->nextHeartbeat) return;
    client->nextHeartbeat = now + OGTuicHeartbeatInterval;
    if (OGQUICDatagramMaximum(client->quic) >= sizeof(command)) OGQUICDatagramSend(client->quic, command, sizeof(command));
    else OGTuicSendCommand(client, command, sizeof(command), NULL, 0);
}

static void OGTuicRecordFailure(OGTuicClient *client)
{
    const char *reason = OGQUICConnectionError(client->quic);
    uint64_t code;
    if (client->closing || OGQUICConnectionState(client->quic) != OGQUICStateClosed) return;
    if (!client->answered && OGQUICConnectionPeerCloseError(client->quic, &code))
        snprintf(client->failure, sizeof(client->failure), "сервер TUIC закрыл соединение до первого ответа, проверьте UUID и пароль");
    else if (reason) snprintf(client->failure, sizeof(client->failure), "%s", reason);
}

static void *OGTuicLoop(void *context)
{
    OGTuicClient *client = context;
    struct pollfd *items = NULL;
    size_t capacity = 0;
    pthread_mutex_lock(&client->lock);
    while (client->alive) {
        size_t count = 2;
        uint64_t now = OGTuicNow(), timeout;
        int wait;
        uint8_t datagram[2048];
        size_t datagramLength;
        if (client->closing) OGQUICConnectionClose(client->quic, 0, "");
        OGTuicSendHeartbeat(client, now);
        OGTuicSendOutgoing(client);
        OGTuicSendDepartures(client);
        while ((datagramLength = OGQUICDatagramReceive(client->quic, datagram, sizeof(datagram))) > 0) {
            OGTuicPacket packet;
            if (OGTuicReadPacket(datagram, datagramLength, &packet) > 0) OGTuicAcceptPacket(client, &packet);
        }
        OGTuicServiceInbound(client);
        for (OGTuicBridge *bridge = client->bridges, *next; bridge; bridge = next) {
            next = bridge->next;
            OGTuicServiceBridge(client, bridge, 0);
        }
        OGTuicFlush(client);
        while (client->outgoing && !OGQUICDatagramsQueued(client->quic) && OGQUICConnectionState(client->quic) == OGQUICStateEstablished) {
            if (!OGTuicSendOutgoing(client)) break;
            OGTuicFlush(client);
        }
        if (OGQUICConnectionState(client->quic) == OGQUICStateClosed) break;
        if (client->bridges || client->sessions || client->departures) client->idleSince = now;
        else if (now - client->idleSince > OGTuicIdleTimeout) {
            client->closing = 1;
            OGQUICConnectionClose(client->quic, 0, "");
            OGTuicFlush(client);
            break;
        }
        for (OGTuicBridge *bridge = client->bridges; bridge; bridge = bridge->next) count++;
        if (count > capacity) {
            struct pollfd *grown = realloc(items, count * sizeof(struct pollfd));
            if (!grown) break;
            items = grown;
            capacity = count;
        }
        items[0].fd = client->socket;
        items[0].events = POLLIN;
        items[1].fd = client->wake[0];
        items[1].events = POLLIN;
        count = 2;
        for (OGTuicBridge *bridge = client->bridges; bridge; bridge = bridge->next) {
            int readable = bridge->stream >= 0 && !bridge->clientClosed && bridge->pending.length < OGTuicBufferLimit;
            short events = (short)((readable ? POLLIN : 0) | (bridge->toClient.length ? POLLOUT : 0));
            bridge->pollIndex = 0;
            if (!events) continue;
            items[count].fd = bridge->fd;
            items[count].events = events;
            bridge->pollIndex = count++;
        }
        for (size_t i = 0; i < count; i++) items[i].revents = 0;
        timeout = OGQUICConnectionTimeout(client->quic);
        now = OGTuicNow();
        wait = timeout <= now ? 0 : timeout - now > 1000 ? 1000 : (int)(timeout - now);
        pthread_mutex_unlock(&client->lock);
        poll(items, (nfds_t)count, wait);
        pthread_mutex_lock(&client->lock);
        if (items[1].revents) {
            uint8_t drain[64];
            while (read(client->wake[0], drain, sizeof(drain)) > 0) {}
        }
        if (items[0].revents) OGTuicReceive(client);
        if (OGQUICConnectionTimeout(client->quic) <= OGTuicNow()) OGQUICConnectionHandleTimeout(client->quic, OGTuicNow());
        for (OGTuicBridge *bridge = client->bridges, *next; bridge; bridge = next) {
            next = bridge->next;
            if (bridge->pollIndex && items[bridge->pollIndex].revents) OGTuicServiceBridge(client, bridge, items[bridge->pollIndex].revents);
        }
    }
    OGTuicRecordFailure(client);
    client->alive = 0;
    while (client->bridges) OGTuicFinishBridge(client, client->bridges);
    for (OGTuicUDPSession *session = client->sessions; session; session = session->next) shutdown(session->loopFd, SHUT_RDWR);
    pthread_cond_broadcast(&client->changed);
    pthread_mutex_unlock(&client->lock);
    free(items);
    OGTuicClientRelease(client);
    return NULL;
}

OGTuicClient *OGTuicClientCreate(const OGTuicOptions *options, OGTuicCertificate *certificate, char *error, size_t errorCapacity)
{
    OGTuicClient *client = calloc(1, sizeof(*client));
    pthread_t thread;
    pthread_attr_t attributes;
    int connected, started;
    if (!client) return NULL;
    client->options = *options;
    client->options.trustedCertificates = NULL;
    client->socket = -1;
    client->wake[0] = client->wake[1] = -1;
    client->references = 1;
    client->nextSession = (uint16_t)arc4random();
    client->nextPacket = (uint16_t)arc4random();
    pthread_mutex_init(&client->lock, NULL);
    pthread_cond_init(&client->changed, NULL);
    if (options->trustedCertificates) {
        size_t length = strlen(options->trustedCertificates);
        client->trustedCertificates = malloc(length + 1);
        if (client->trustedCertificates) memcpy(client->trustedCertificates, options->trustedCertificates, length + 1);
    }
    if (pipe(client->wake) != 0) {
        client->wake[0] = client->wake[1] = -1;
        snprintf(error, errorCapacity, "pipe() failed");
        OGTuicDestroy(client);
        return NULL;
    }
    fcntl(client->wake[0], F_SETFL, fcntl(client->wake[0], F_GETFL, 0) | O_NONBLOCK);
    fcntl(client->wake[1], F_SETFL, fcntl(client->wake[1], F_GETFL, 0) | O_NONBLOCK);
    connected = OGTuicConnect(client, error, errorCapacity);
    if (certificate) {
        memset(certificate, 0, sizeof(*certificate));
        certificate->observed = OGQUICConnectionPeerCertificateHash(client->quic, certificate->certificate);
        certificate->changed = OGQUICConnectionCertificateChanged(client->quic);
    }
    if (!connected) {
        OGTuicDestroy(client);
        return NULL;
    }
    client->alive = 1;
    client->idleSince = OGTuicNow();
    client->nextHeartbeat = client->idleSince + OGTuicHeartbeatInterval;
    client->references++;
    pthread_attr_init(&attributes);
    pthread_attr_setdetachstate(&attributes, PTHREAD_CREATE_DETACHED);
    started = pthread_create(&thread, &attributes, OGTuicLoop, client) == 0;
    pthread_attr_destroy(&attributes);
    if (!started) {
        snprintf(error, errorCapacity, "pthread_create() failed");
        OGTuicDestroy(client);
        return NULL;
    }
    return client;
}

OGTuicBridge *OGTuicTCPStart(OGTuicClient *client, int fd, const char *host, uint16_t port, const uint8_t *initial, size_t initialLength)
{
    OGTuicBridge *bridge = calloc(1, sizeof(*bridge));
    uint8_t command[2 + OGTuicAddressLimit];
    size_t addressLength = OGTuicEncodeAddress(command + 2, host, port);
    int flags = fcntl(fd, F_GETFL, 0);
    if (!bridge) return NULL;
    command[0] = OGTuicVersion;
    command[1] = OGTuicCommandConnect;
    if (!addressLength || flags < 0 || fcntl(fd, F_SETFL, flags | O_NONBLOCK) < 0) {
        free(bridge);
        return NULL;
    }
    bridge->client = client;
    bridge->fd = fd;
    bridge->stream = -1;
    bridge->activity = OGTuicNow();
    if (OGQUICBufferAppend(&bridge->pending, command, 2 + addressLength) && OGQUICBufferAppend(&bridge->pending, initial, initialLength)) {
        pthread_mutex_lock(&client->lock);
        if (client->alive && !client->closing) {
            client->references++;
            bridge->next = client->bridges;
            client->bridges = bridge;
            OGTuicWake(client);
            pthread_mutex_unlock(&client->lock);
            return bridge;
        }
        pthread_mutex_unlock(&client->lock);
    }
    fcntl(fd, F_SETFL, flags);
    OGQUICBufferFree(&bridge->pending);
    free(bridge);
    return NULL;
}

void OGTuicTCPCancel(OGTuicBridge *bridge)
{
    OGTuicClient *client = bridge->client;
    pthread_mutex_lock(&client->lock);
    bridge->cancelled = 1;
    OGTuicWake(client);
    pthread_mutex_unlock(&client->lock);
}

int OGTuicTCPWait(OGTuicBridge *bridge)
{
    OGTuicClient *client = bridge->client;
    int result;
    pthread_mutex_lock(&client->lock);
    while (!bridge->done) pthread_cond_wait(&client->changed, &client->lock);
    result = bridge->result;
    pthread_mutex_unlock(&client->lock);
    free(bridge);
    OGTuicClientRelease(client);
    return result;
}

static int OGTuicPickSession(OGTuicClient *client, uint16_t *id)
{
    for (int attempt = 0; attempt < 65536; attempt++) {
        uint16_t candidate = ++client->nextSession;
        OGTuicDeparture *departure = client->departures;
        while (departure && departure->session != candidate) departure = departure->next;
        if (departure || OGTuicFindSession(client, candidate)) continue;
        *id = candidate;
        return 1;
    }
    return 0;
}

OGTuicUDPSession *OGTuicUDPOpen(OGTuicClient *client)
{
    OGTuicUDPSession *session = calloc(1, sizeof(*session));
    int pair[2];
    if (!session) return NULL;
    if (socketpair(AF_UNIX, SOCK_DGRAM, 0, pair) != 0) {
        free(session);
        return NULL;
    }
    fcntl(pair[0], F_SETFL, fcntl(pair[0], F_GETFL, 0) | O_NONBLOCK);
    OGCoreSocketPrepare(pair[0]);
    OGTuicGrowBuffer(pair[0], SO_SNDBUF, OGTuicDatagramBuffer, 16384);
    OGTuicGrowBuffer(pair[1], SO_RCVBUF, OGTuicDatagramBuffer, 16384);
    session->loopFd = pair[0];
    session->callerFd = pair[1];
    session->client = client;
    pthread_mutex_lock(&client->lock);
    if (!client->alive || client->closing || !OGTuicPickSession(client, &session->id)) {
        pthread_mutex_unlock(&client->lock);
        close(pair[0]);
        close(pair[1]);
        free(session);
        return NULL;
    }
    client->references++;
    session->next = client->sessions;
    client->sessions = session;
    pthread_mutex_unlock(&client->lock);
    return session;
}

int OGTuicUDPDescriptor(OGTuicUDPSession *session)
{
    return session->callerFd;
}

int OGTuicUDPSend(OGTuicUDPSession *session, const char *host, uint16_t port, const uint8_t *payload, size_t length)
{
    OGTuicClient *client = session->client;
    OGTuicOutgoing *message = length <= OGTuicMessageLimit ? malloc(sizeof(OGTuicOutgoing) + length) : NULL;
    int alive;
    if (!message) return 0;
    message->addressLength = OGTuicEncodeAddress(message->address, host, port);
    if (!message->addressLength) {
        free(message);
        return 0;
    }
    message->length = length;
    message->session = session->id;
    message->next = NULL;
    if (length) memcpy(message->payload, payload, length);
    pthread_mutex_lock(&client->lock);
    alive = client->alive && !client->closing;
    if (!alive || client->outgoingCount >= OGTuicOutgoingLimit || client->outgoingBytes + length > OGTuicOutgoingBytes) {
        pthread_mutex_unlock(&client->lock);
        free(message);
        return alive;
    }
    message->packet = client->nextPacket++;
    message->time = OGTuicNow();
    if (client->outgoingTail) client->outgoingTail->next = message;
    else client->outgoing = message;
    client->outgoingTail = message;
    client->outgoingCount++;
    client->outgoingBytes += length;
    session->used = 1;
    OGTuicWake(client);
    pthread_mutex_unlock(&client->lock);
    return 1;
}

void OGTuicUDPClose(OGTuicUDPSession *session)
{
    OGTuicClient *client = session->client;
    OGTuicDeparture *departure = session->used ? calloc(1, sizeof(*departure)) : NULL;
    OGTuicUDPSession **link;
    pthread_mutex_lock(&client->lock);
    link = &client->sessions;
    while (*link && *link != session) link = &(*link)->next;
    if (*link) *link = session->next;
    close(session->loopFd);
    if (departure) {
        departure->session = session->id;
        departure->next = client->departures;
        client->departures = departure;
        OGTuicWake(client);
    }
    pthread_mutex_unlock(&client->lock);
    close(session->callerFd);
    free(session);
    OGTuicClientRelease(client);
}
