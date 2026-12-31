#include "OGHysteria.h"
#include "OGCoreQUIC.h"
#include "OGCoreQUICTLS.h"
#include "OGCoreQPACK.h"
#include "OGCoreSOCKS.h"
#include "OGCoreSocket.h"
#include "monocypher.h"

#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <poll.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>
#ifdef __APPLE__
#include <mach/mach_time.h>
#endif

enum {
    OGHysteriaBridgeNew = 0,
    OGHysteriaBridgeWaiting,
    OGHysteriaBridgeRelaying
};

enum {
    OGHysteriaBufferLimit = 256 * 1024,
    OGHysteriaOutgoingLimit = 512,
    OGHysteriaFragmentGroups = 16,
    OGHysteriaFragmentLimit = 255,
    OGHysteriaMessageLimit = 65535,
    OGHysteriaSocketBuffer = 2 * 1024 * 1024,
    OGHysteriaDatagramBuffer = 256 * 1024,
    OGHysteriaPeerStreamLimit = 16,
    OGHysteriaSaltLength = 8,
    OGHysteriaPacketLimit = 2048,
    OGHysteriaChunkHeader = 5,
    OGHysteriaChunkMinimum = 2,
    OGHysteriaChunkMaximum = 8,
    OGHysteriaChunkGroups = 8,
    OGHysteriaFragmentDefaultMinimum = 512,
    OGHysteriaFragmentDefaultMaximum = 1200
};

static const uint64_t OGHysteriaHandshakeTimeout = 10000;
static const uint64_t OGHysteriaIdleTimeout = 120000;
static const uint64_t OGHysteriaResponseTimeout = 15000;
static const uint64_t OGHysteriaFarewellTimeout = 120000;
static const uint64_t OGHysteriaResponseTextLimit = 65536;
static const uint64_t OGHysteriaFragmentTimeout = 10000;
static const uint64_t OGHysteriaOutgoingTimeout = 500;
static const uint64_t OGHysteriaChunkTimeout = 8000;
static const uint32_t OGHysteriaHopInterval = 30000;
static const uint32_t OGHysteriaHopMinimum = 5000;
static const uint64_t OGHysteriaMinimumRate = 8192;
static const uint64_t OGHysteriaMaximumRate = 1250000000;

struct OGHysteriaBridge {
    OGHysteriaClient *client;
    int fd;
    int64_t stream;
    int state;
    int result;
    int done;
    OGQUICBuffer pending;
    OGQUICBuffer response;
    OGQUICBuffer toClient;
    int clientClosed;
    int streamFinished;
    int finQueued;
    int shutdownSent;
    uint64_t started;
    struct OGHysteriaBridge *next;
    int cancelled;
    uint64_t activity;
};

struct OGHysteriaUDPSession {
    OGHysteriaClient *client;
    uint32_t id;
    int callerFd;
    int loopFd;
    struct OGHysteriaUDPSession *next;
};

typedef struct OGHysteriaOutgoing {
    uint32_t session;
    uint16_t packet;
    uint64_t time;
    size_t addressLength;
    size_t length;
    struct OGHysteriaOutgoing *next;
    char address[300];
    uint8_t payload[1];
} OGHysteriaOutgoing;

typedef struct {
    int used;
    uint32_t session;
    uint16_t packet;
    uint8_t count;
    uint8_t received;
    uint64_t time;
    size_t length;
    size_t addressLength;
    char address[300];
    OGQUICBuffer *parts;
    uint8_t present[OGHysteriaFragmentLimit];
} OGHysteriaFragments;

typedef struct {
    int used;
    uint8_t message;
    uint8_t count;
    uint8_t received;
    uint8_t present;
    uint64_t time;
    OGQUICBuffer parts[OGHysteriaChunkMaximum];
} OGHysteriaChunks;

struct OGHysteriaClient {
    pthread_mutex_t lock;
    pthread_cond_t changed;
    int references;
    OGHysteriaOptions options;
    char *trustedCertificates;
    int socket;
    int wake[2];
    OGQUICConnection *quic;
    int alive;
    int closing;
    int udpSupported;
    int automaticRate;
    uint64_t serverRate;
    OGHysteriaBridge *bridges;
    OGHysteriaUDPSession *sessions;
    OGHysteriaOutgoing *outgoing;
    OGHysteriaOutgoing *outgoingTail;
    size_t outgoingCount;
    OGHysteriaFragments fragments[OGHysteriaFragmentGroups];
    OGHysteriaChunks chunks[OGHysteriaChunkGroups];
    uint8_t nextMessage;
    uint32_t nextSession;
    uint16_t nextPacket;
    int64_t peerStreams[OGHysteriaPeerStreamLimit];
    size_t peerStreamCount;
    uint64_t idleSince;
    struct sockaddr_storage address;
    socklen_t addressLength;
    uint64_t nextHop;
};

static uint64_t OGHysteriaNow(void)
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

static uint16_t OGHysteriaPickPort(const OGHysteriaOptions *options)
{
    uint32_t total = 0, pick;
    for (size_t i = 0; i < options->hopPortCount; i++) total += (uint32_t)(options->hopPorts[i][1] - options->hopPorts[i][0]) + 1;
    if (!total) return options->port;
    pick = arc4random() % total;
    for (size_t i = 0; i < options->hopPortCount; i++) {
        uint32_t size = (uint32_t)(options->hopPorts[i][1] - options->hopPorts[i][0]) + 1;
        if (pick < size) return (uint16_t)(options->hopPorts[i][0] + pick);
        pick -= size;
    }
    return options->port;
}

static void OGHysteriaSetPort(struct sockaddr_storage *address, uint16_t port)
{
    if (address->ss_family == AF_INET) ((struct sockaddr_in *)address)->sin_port = htons(port);
    else if (address->ss_family == AF_INET6) ((struct sockaddr_in6 *)address)->sin6_port = htons(port);
}

static uint32_t OGHysteriaHopDelay(const OGHysteriaClient *client)
{
    uint32_t interval = client->options.hopInterval ? client->options.hopInterval : OGHysteriaHopInterval;
    return interval < OGHysteriaHopMinimum ? OGHysteriaHopMinimum : interval;
}

static void OGHysteriaGrowBuffer(int fd, int option, int size, int minimum)
{
    while (size >= minimum && setsockopt(fd, SOL_SOCKET, option, &size, sizeof(size)) != 0) size /= 2;
}

static void OGHysteriaHop(OGHysteriaClient *client, uint64_t now)
{
    if (!client->options.hopPortCount || now < client->nextHop) return;
    client->nextHop = now + OGHysteriaHopDelay(client);
    OGHysteriaSetPort(&client->address, OGHysteriaPickPort(&client->options));
    connect(client->socket, (struct sockaddr *)&client->address, client->addressLength);
}

static void OGHysteriaRandom(uint8_t *bytes, size_t length)
{
    while (length) {
        uint32_t value = arc4random();
        size_t chunk = length < 4 ? length : 4;
        memcpy(bytes, &value, chunk);
        bytes += chunk;
        length -= chunk;
    }
}

static size_t OGHysteriaVarintLength(uint64_t value)
{
    return value < 64 ? 1 : value < 16384 ? 2 : value < 1073741824 ? 4 : 8;
}

static size_t OGHysteriaVarintWrite(uint8_t *out, uint64_t value)
{
    size_t length = OGHysteriaVarintLength(value);
    uint8_t prefix = length == 1 ? 0 : length == 2 ? 0x40 : length == 4 ? 0x80 : 0xc0;
    for (size_t i = 0; i < length; i++) out[i] = (uint8_t)(value >> (8 * (length - 1 - i)));
    out[0] |= prefix;
    return length;
}

static int OGHysteriaVarintRead(const uint8_t *bytes, size_t length, size_t *offset, uint64_t *value)
{
    size_t size;
    if (*offset >= length) return 0;
    size = (size_t)1 << (bytes[*offset] >> 6);
    if (*offset + size > length) return 0;
    *value = bytes[*offset] & 0x3f;
    for (size_t i = 1; i < size; i++) *value = (*value << 8) | bytes[*offset + i];
    *offset += size;
    return 1;
}

static void OGHysteriaObfuscate(const OGHysteriaClient *client, const uint8_t *salt, uint8_t *bytes, size_t length)
{
    uint8_t key[32], material[256 + OGHysteriaSaltLength];
    size_t passwordLength = strlen(client->options.obfsPassword);
    memcpy(material, client->options.obfsPassword, passwordLength);
    memcpy(material + passwordLength, salt, OGHysteriaSaltLength);
    crypto_blake2b(key, sizeof(key), material, passwordLength + OGHysteriaSaltLength);
    for (size_t i = 0; i < length; i++) bytes[i] ^= key[i % sizeof(key)];
}

static void OGHysteriaSendObfuscated(OGHysteriaClient *client, uint8_t *packet, size_t length)
{
    OGHysteriaRandom(packet, OGHysteriaSaltLength);
    OGHysteriaObfuscate(client, packet, packet + OGHysteriaSaltLength, length);
    OGCoreSocketSend(client->socket, packet, length + OGHysteriaSaltLength);
}

static void OGHysteriaSendChunks(OGHysteriaClient *client, const uint8_t *bytes, size_t length)
{
    uint8_t packet[OGHysteriaPacketLimit];
    size_t count = OGHysteriaChunkMinimum + arc4random() % (OGHysteriaChunkMaximum - OGHysteriaChunkMinimum + 1), size = length / count;
    uint8_t message = client->nextMessage++;
    for (size_t index = 0; index < count; index++) {
        uint8_t *frame = packet + OGHysteriaSaltLength;
        size_t part = index + 1 < count ? size : length - size * index;
        size_t total = OGHysteriaSaltLength + OGHysteriaChunkHeader + part, padding = 0;
        size_t minimum = client->options.fragmentMinimum > total ? client->options.fragmentMinimum : total;
        if (minimum <= client->options.fragmentMaximum) padding = minimum - total + arc4random() % (client->options.fragmentMaximum - minimum + 1);
        frame[0] = 0x80;
        frame[1] = message;
        frame[2] = (uint8_t)((index << 4) | count);
        frame[3] = (uint8_t)(padding >> 8);
        frame[4] = (uint8_t)padding;
        OGHysteriaRandom(frame + OGHysteriaChunkHeader, padding);
        memcpy(frame + OGHysteriaChunkHeader + padding, bytes + size * index, part);
        OGHysteriaSendObfuscated(client, packet, OGHysteriaChunkHeader + padding + part);
    }
}

static void OGHysteriaClearChunks(OGHysteriaChunks *group)
{
    for (int i = 0; i < OGHysteriaChunkMaximum; i++) OGQUICBufferFree(&group->parts[i]);
    memset(group, 0, sizeof(*group));
}

static void OGHysteriaAcceptChunk(OGHysteriaClient *client, const uint8_t *frame, size_t length)
{
    uint8_t packet[OGHysteriaPacketLimit], index, count;
    OGHysteriaChunks *group = NULL, *oldest = NULL;
    uint64_t now = OGHysteriaNow();
    size_t offset, total = 0;
    if (length < OGHysteriaChunkHeader) return;
    index = frame[2] >> 4;
    count = frame[2] & 0x0f;
    offset = OGHysteriaChunkHeader + (((size_t)frame[3] << 8) | frame[4]);
    if (count < OGHysteriaChunkMinimum || count > OGHysteriaChunkMaximum || index >= count || offset > length) return;
    for (int i = 0; i < OGHysteriaChunkGroups; i++) {
        OGHysteriaChunks *candidate = &client->chunks[i];
        if (candidate->used && now - candidate->time > OGHysteriaChunkTimeout) OGHysteriaClearChunks(candidate);
        if (candidate->used && candidate->message == frame[1]) group = candidate;
        if (!oldest || (oldest->used && (!candidate->used || candidate->time < oldest->time))) oldest = candidate;
    }
    if (group && group->count != count) return;
    if (!group) {
        group = oldest;
        OGHysteriaClearChunks(group);
        group->used = 1;
        group->message = frame[1];
        group->count = count;
        group->time = now;
    }
    if (group->present & (1 << index)) return;
    if (!OGQUICBufferAppend(&group->parts[index], frame + offset, length - offset)) return;
    group->present |= (uint8_t)(1 << index);
    if (++group->received < count) return;
    for (int i = 0; i < count; i++) {
        if (total + group->parts[i].length > sizeof(packet)) {
            total = 0;
            break;
        }
        if (group->parts[i].length) memcpy(packet + total, group->parts[i].data, group->parts[i].length);
        total += group->parts[i].length;
    }
    OGHysteriaClearChunks(group);
    if (total) OGQUICConnectionReceive(client->quic, packet, total, now);
}

static void OGHysteriaFlush(OGHysteriaClient *client)
{
    uint8_t packet[OGHysteriaSaltLength + OGQUICDatagramLimit];
    size_t length;
    int obfuscated = client->options.obfsPassword[0] != 0;
    while ((length = OGQUICConnectionSend(client->quic, packet + OGHysteriaSaltLength, OGQUICDatagramLimit, OGHysteriaNow())) > 0) {
        if (obfuscated && client->options.fragmentsHandshake && (packet[OGHysteriaSaltLength] & 0x80)) {
            OGHysteriaSendChunks(client, packet + OGHysteriaSaltLength, length);
        } else if (obfuscated) {
            OGHysteriaSendObfuscated(client, packet, length);
        } else {
            OGCoreSocketSend(client->socket, packet + OGHysteriaSaltLength, length);
        }
    }
}

static void OGHysteriaReceive(OGHysteriaClient *client)
{
    uint8_t packet[OGHysteriaPacketLimit];
    for (int burst = 0; burst < 256; burst++) {
        ssize_t length = recv(client->socket, packet, sizeof(packet), 0);
        if (length <= 0) return;
        if (client->options.obfsPassword[0]) {
            if (length <= OGHysteriaSaltLength) continue;
            OGHysteriaObfuscate(client, packet, packet + OGHysteriaSaltLength, (size_t)length - OGHysteriaSaltLength);
            if (client->options.fragmentsHandshake && (packet[OGHysteriaSaltLength] & 0x80))
                OGHysteriaAcceptChunk(client, packet + OGHysteriaSaltLength, (size_t)length - OGHysteriaSaltLength);
            else OGQUICConnectionReceive(client->quic, packet + OGHysteriaSaltLength, (size_t)length - OGHysteriaSaltLength, OGHysteriaNow());
        } else {
            OGQUICConnectionReceive(client->quic, packet, (size_t)length, OGHysteriaNow());
        }
    }
}

static void OGHysteriaPump(OGHysteriaClient *client, int waitMilliseconds)
{
    struct pollfd item;
    uint64_t now, timeout;
    int wait = waitMilliseconds;
    OGHysteriaFlush(client);
    timeout = OGQUICConnectionTimeout(client->quic);
    now = OGHysteriaNow();
    if (timeout <= now) wait = 0;
    else if (timeout - now < (uint64_t)wait) wait = (int)(timeout - now);
    item.fd = client->socket;
    item.events = POLLIN;
    item.revents = 0;
    if (poll(&item, 1, wait) > 0) OGHysteriaReceive(client);
    if (OGQUICConnectionTimeout(client->quic) <= OGHysteriaNow()) OGQUICConnectionHandleTimeout(client->quic, OGHysteriaNow());
    OGHysteriaFlush(client);
}

typedef struct {
    int *status;
    int *udp;
    int automatic;
    uint64_t rate;
} OGHysteriaResponseHeaders;

static int OGHysteriaParseRate(const char *text, uint64_t *rate)
{
    uint64_t value = 0;
    if (!*text) return 0;
    for (; *text; text++) {
        unsigned digit = (unsigned)(*text - '0');
        if (digit > 9) return 0;
        value = value > (UINT64_MAX - digit) / 10 ? UINT64_MAX : value * 10 + digit;
    }
    *rate = value;
    return 1;
}

static int OGHysteriaResponseHeader(void *context, const char *name, const char *value)
{
    OGHysteriaResponseHeaders *headers = context;
    if (!strcmp(name, ":status")) *headers->status = atoi(value);
    else if (!strcasecmp(name, "hysteria-udp")) *headers->udp = !strcasecmp(value, "true");
    else if (!strcasecmp(name, "hysteria-cc-rx")) headers->automatic = !OGHysteriaParseRate(value, &headers->rate);
    return 1;
}

static int OGHysteriaDecodeHeaders(OGHysteriaClient *client, const uint8_t *block, size_t length, int *status, int *udp)
{
    OGHysteriaResponseHeaders headers = {status, udp, 0, 0};
    if (!OGQPACKDecode(block, length, OGHysteriaResponseHeader, &headers)) return 0;
    client->automaticRate = headers.automatic;
    client->serverRate = headers.rate;
    return 1;
}

static uint64_t OGHysteriaClampRate(uint64_t rate)
{
    if (!rate) return 0;
    return rate < OGHysteriaMinimumRate ? OGHysteriaMinimumRate : rate > OGHysteriaMaximumRate ? OGHysteriaMaximumRate : rate;
}

static void OGHysteriaApplyRate(OGHysteriaClient *client)
{
    uint64_t rate = client->automaticRate ? 0 : client->options.uploadRate;
    if (rate && client->serverRate && client->serverRate < rate) rate = client->serverRate;
    OGQUICConnectionSetBandwidth(client->quic, rate, client->automaticRate ? 0 : client->serverRate);
}

static int OGHysteriaWriteAuthentication(OGHysteriaClient *client, int64_t stream)
{
    uint8_t block[2048], frame[2100], padding[64];
    char paddingText[sizeof(padding) + 1], rate[24];
    size_t length = 0, frameLength = 0, paddingLength = 16 + arc4random() % 48;
    OGHysteriaRandom(padding, paddingLength);
    for (size_t i = 0; i < paddingLength; i++) paddingText[i] = (char)('a' + padding[i] % 26);
    paddingText[paddingLength] = 0;
    snprintf(rate, sizeof(rate), "%llu", (unsigned long long)client->options.downloadRate);
    block[length++] = 0;
    block[length++] = 0;
    length += OGQPACKInteger(block + length, 0xc0, 6, 20);
    length += OGQPACKInteger(block + length, 0xc0, 6, 23);
    length += OGQPACKNameReference(block + length, 0, "hysteria");
    length += OGQPACKNameReference(block + length, 1, "/auth");
    length += OGQPACKLiteral(block + length, "hysteria-auth", client->options.auth);
    length += OGQPACKLiteral(block + length, "hysteria-cc-rx", rate);
    length += OGQPACKLiteral(block + length, "hysteria-padding", paddingText);
    frameLength += OGHysteriaVarintWrite(frame, 0x01);
    frameLength += OGHysteriaVarintWrite(frame + frameLength, length);
    memcpy(frame + frameLength, block, length);
    frameLength += length;
    return OGQUICStreamWrite(client->quic, stream, frame, frameLength, 1) == frameLength;
}

static int OGHysteriaReadAuthentication(OGHysteriaClient *client, int64_t stream, OGQUICBuffer *buffer, int *status)
{
    uint8_t chunk[4096];
    int finished = 0;
    size_t length;
    while ((length = OGQUICStreamRead(client->quic, stream, chunk, sizeof(chunk), &finished)) > 0)
        if (!OGQUICBufferAppend(buffer, chunk, length)) return -1;
    while (buffer->length) {
        size_t offset = 0;
        uint64_t type, size;
        if (!OGHysteriaVarintRead(buffer->data, buffer->length, &offset, &type) || !OGHysteriaVarintRead(buffer->data, buffer->length, &offset, &size)) break;
        if (size > 65536) return -1;
        if (offset + size > buffer->length) break;
        if (type == 0x01) {
            int udp = 0;
            if (!OGHysteriaDecodeHeaders(client, buffer->data + offset, (size_t)size, status, &udp)) return -1;
            client->udpSupported = udp;
            return 1;
        }
        OGQUICBufferConsume(buffer, offset + (size_t)size);
    }
    return finished ? -1 : 0;
}

static int OGHysteriaConnect(OGHysteriaClient *client, char *error, size_t errorCapacity)
{
    OGCoreSocketAddress addresses[OGCoreSocketAddressLimit];
    int addressCount;
    OGQUICOptions options;
    uint64_t deadline;
    int64_t control, request;
    OGQUICBuffer response = {0};
    int status = 0, state = 0;
    static const uint8_t settings[] = {0x00, 0x04, 0x00};
    addressCount = OGCoreSocketResolve(client->options.host, OGHysteriaPickPort(&client->options), 5.0, addresses, OGCoreSocketAddressLimit, NULL);
    if (!addressCount) {
        snprintf(error, errorCapacity, "не удалось найти адрес %s", client->options.host);
        return 0;
    }
    OGCoreSocketOrderAddresses(addresses, addressCount, OGCoreSocketPreferredFamily(client->options.host) ? OGCoreSocketPreferredFamily(client->options.host) : AF_INET);
    client->socket = -1;
    for (int i = 0; i < addressCount && client->socket < 0; i++) {
        int fd = socket(addresses[i].storage.ss_family, SOCK_DGRAM, IPPROTO_UDP);
        int flags;
        if (fd < 0) continue;
        flags = fcntl(fd, F_GETFL, 0);
        if (addresses[i].length > sizeof(client->address) || OGCoreSocketPrepare(fd) < 0 || flags < 0 || fcntl(fd, F_SETFL, flags | O_NONBLOCK) < 0 ||
            connect(fd, (struct sockaddr *)&addresses[i].storage, addresses[i].length) != 0) {
            close(fd);
            continue;
        }
        OGHysteriaGrowBuffer(fd, SO_RCVBUF, OGHysteriaSocketBuffer, 65536);
        OGHysteriaGrowBuffer(fd, SO_SNDBUF, OGHysteriaDatagramBuffer, 16384);
        memcpy(&client->address, &addresses[i].storage, addresses[i].length);
        client->addressLength = addresses[i].length;
        client->socket = fd;
    }
    if (client->socket < 0) {
        snprintf(error, errorCapacity, "не удалось открыть UDP-сокет");
        return 0;
    }
    memset(&options, 0, sizeof(options));
    options.serverName = client->options.serverName[0] ? client->options.serverName : client->options.host;
    options.alpn = "h3";
    options.insecure = client->options.insecure;
    options.pinnedCertificateHash = client->options.hasPin ? client->options.pin : NULL;
    options.rememberedCertificateHash = client->options.hasRememberedCertificate ? client->options.rememberedCertificate : NULL;
    options.trustedCertificates = client->trustedCertificates;
    options.idleTimeout = 30000;
    options.keepAliveInterval = 10000;
    options.enableDatagrams = 1;
    client->quic = OGQUICConnectionCreate(&options, OGHysteriaNow());
    if (!client->quic) {
        snprintf(error, errorCapacity, "не удалось создать QUIC-соединение");
        return 0;
    }
    deadline = OGHysteriaNow() + OGHysteriaHandshakeTimeout;
    while (OGQUICConnectionState(client->quic) == OGQUICStateHandshaking && OGHysteriaNow() < deadline && !client->closing) OGHysteriaPump(client, 50);
    if (OGQUICConnectionState(client->quic) != OGQUICStateEstablished) {
        const char *reason = OGQUICConnectionError(client->quic);
        snprintf(error, errorCapacity, "%s", reason ? reason : "сервер не ответил на QUIC-рукопожатие");
        return 0;
    }
    OGCoreSocketRememberFamily(client->options.host, ((struct sockaddr *)&client->address)->sa_family);
    control = OGQUICStreamOpen(client->quic, 0);
    request = OGQUICStreamOpen(client->quic, 1);
    if (control < 0 || request < 0 || OGQUICStreamWrite(client->quic, control, settings, sizeof(settings), 0) != sizeof(settings) ||
        !OGHysteriaWriteAuthentication(client, request)) {
        snprintf(error, errorCapacity, "не удалось отправить запрос авторизации");
        return 0;
    }
    while (OGQUICConnectionState(client->quic) == OGQUICStateEstablished && OGHysteriaNow() < deadline && !client->closing) {
        int64_t peer;
        uint8_t discard[1024];
        int finished;
        OGHysteriaPump(client, 50);
        while ((peer = OGQUICStreamAccept(client->quic)) >= 0)
            if (client->peerStreamCount < OGHysteriaPeerStreamLimit) client->peerStreams[client->peerStreamCount++] = peer;
        for (size_t i = 0; i < client->peerStreamCount; i++)
            while (OGQUICStreamRead(client->quic, client->peerStreams[i], discard, sizeof(discard), &finished) > 0) {}
        state = OGHysteriaReadAuthentication(client, request, &response, &status);
        if (state) break;
    }
    OGQUICBufferFree(&response);
    if (state <= 0 || status != 233) {
        const char *reason = OGQUICConnectionError(client->quic);
        if (status && status != 233) snprintf(error, errorCapacity, "сервер отклонил авторизацию (HTTP %d)", status);
        else snprintf(error, errorCapacity, "%s", reason ? reason : "сервер не ответил на авторизацию");
        return 0;
    }
    OGHysteriaApplyRate(client);
    if (client->peerStreamCount < OGHysteriaPeerStreamLimit) client->peerStreams[client->peerStreamCount++] = request;
    OGHysteriaFlush(client);
    return 1;
}

static void OGHysteriaClearFragments(OGHysteriaFragments *group)
{
    for (int i = 0; group->parts && i < group->count; i++) OGQUICBufferFree(&group->parts[i]);
    free(group->parts);
    memset(group, 0, sizeof(*group));
}

static void OGHysteriaDestroy(OGHysteriaClient *client)
{
    while (client->outgoing) {
        OGHysteriaOutgoing *next = client->outgoing->next;
        free(client->outgoing);
        client->outgoing = next;
    }
    for (int i = 0; i < OGHysteriaFragmentGroups; i++) OGHysteriaClearFragments(&client->fragments[i]);
    for (int i = 0; i < OGHysteriaChunkGroups; i++) OGHysteriaClearChunks(&client->chunks[i]);
    if (client->quic) OGQUICConnectionDestroy(client->quic);
    if (client->socket >= 0) close(client->socket);
    if (client->wake[0] >= 0) close(client->wake[0]);
    if (client->wake[1] >= 0) close(client->wake[1]);
    free(client->trustedCertificates);
    pthread_cond_destroy(&client->changed);
    pthread_mutex_destroy(&client->lock);
    crypto_wipe(client, sizeof(*client));
    free(client);
}

void OGHysteriaClientRetain(OGHysteriaClient *client)
{
    pthread_mutex_lock(&client->lock);
    client->references++;
    pthread_mutex_unlock(&client->lock);
}

void OGHysteriaClientRelease(OGHysteriaClient *client)
{
    int references;
    if (!client) return;
    pthread_mutex_lock(&client->lock);
    references = --client->references;
    pthread_mutex_unlock(&client->lock);
    if (!references) OGHysteriaDestroy(client);
}

static void OGHysteriaWake(OGHysteriaClient *client)
{
    uint8_t byte = 1;
    if (write(client->wake[1], &byte, 1) < 0) {}
}

void OGHysteriaClientClose(OGHysteriaClient *client)
{
    pthread_mutex_lock(&client->lock);
    client->closing = 1;
    OGHysteriaWake(client);
    pthread_mutex_unlock(&client->lock);
}

int OGHysteriaClientAlive(OGHysteriaClient *client)
{
    int alive;
    pthread_mutex_lock(&client->lock);
    alive = client->alive && !client->closing;
    pthread_mutex_unlock(&client->lock);
    return alive;
}

static void OGHysteriaFinishBridge(OGHysteriaClient *client, OGHysteriaBridge *bridge, int result)
{
    OGHysteriaBridge **link = &client->bridges;
    if (bridge->stream >= 0 && OGQUICStreamExists(client->quic, bridge->stream) && !(bridge->streamFinished && bridge->finQueued))
        OGQUICStreamReset(client->quic, bridge->stream, 0x100);
    if (bridge->fd >= 0) close(bridge->fd);
    bridge->fd = -1;
    while (*link && *link != bridge) link = &(*link)->next;
    if (*link) *link = bridge->next;
    OGQUICBufferFree(&bridge->pending);
    OGQUICBufferFree(&bridge->response);
    OGQUICBufferFree(&bridge->toClient);
    if (bridge->state != OGHysteriaBridgeRelaying || !result) bridge->result = 0;
    bridge->done = 1;
    pthread_cond_broadcast(&client->changed);
}

static int OGHysteriaParseResponse(OGHysteriaBridge *bridge)
{
    size_t offset = 1;
    uint64_t messageLength, paddingLength;
    if (bridge->response.length < 1) return 0;
    if (!OGHysteriaVarintRead(bridge->response.data, bridge->response.length, &offset, &messageLength)) return 0;
    if (messageLength > OGHysteriaResponseTextLimit) return -1;
    if (offset + messageLength > bridge->response.length) return 0;
    offset += (size_t)messageLength;
    if (!OGHysteriaVarintRead(bridge->response.data, bridge->response.length, &offset, &paddingLength)) return 0;
    if (paddingLength > OGHysteriaResponseTextLimit) return -1;
    if (offset + paddingLength > bridge->response.length) return 0;
    offset += (size_t)paddingLength;
    if (bridge->response.data[0] != 0) return -1;
    if (!OGQUICBufferAppend(&bridge->toClient, bridge->response.data + offset, bridge->response.length - offset)) return -1;
    OGQUICBufferFree(&bridge->response);
    return 1;
}

static void OGHysteriaServiceBridge(OGHysteriaClient *client, OGHysteriaBridge *bridge, short revents)
{
    uint8_t chunk[16384];
    int finished = 0;
    size_t length;
    uint64_t now = OGHysteriaNow();
    if (bridge->cancelled) {
        OGHysteriaFinishBridge(client, bridge, 0);
        return;
    }
    if (bridge->state == OGHysteriaBridgeNew) {
        bridge->stream = OGQUICStreamOpen(client->quic, 1);
        if (bridge->stream < 0) {
            if (now - bridge->started > OGHysteriaResponseTimeout) OGHysteriaFinishBridge(client, bridge, 0);
            return;
        }
        bridge->state = OGHysteriaBridgeWaiting;
    }
    if ((revents & POLLIN) && !bridge->clientClosed && bridge->pending.length < OGHysteriaBufferLimit) {
        ssize_t received = recv(bridge->fd, chunk, sizeof(chunk), 0);
        if (received > 0) {
            OGQUICBufferAppend(&bridge->pending, chunk, (size_t)received);
            bridge->activity = now;
        }
        else if (received == 0 || (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR)) {
            bridge->clientClosed = 1;
            bridge->activity = now;
        }
    }
    if (bridge->pending.length) {
        size_t written = OGQUICStreamWrite(client->quic, bridge->stream, bridge->pending.data, bridge->pending.length, 0);
        if (written) bridge->activity = now;
        OGQUICBufferConsume(&bridge->pending, written);
    }
    if (bridge->clientClosed && !bridge->pending.length && !bridge->finQueued &&
        OGQUICStreamWrite(client->quic, bridge->stream, NULL, 0, 1) == 0 && OGQUICStreamExists(client->quic, bridge->stream)) bridge->finQueued = 1;
    while (bridge->toClient.length < OGHysteriaBufferLimit && !bridge->streamFinished) {
        OGQUICBuffer *target = bridge->state == OGHysteriaBridgeWaiting ? &bridge->response : &bridge->toClient;
        length = OGQUICStreamRead(client->quic, bridge->stream, chunk, sizeof(chunk), &finished);
        if (length) {
            OGQUICBufferAppend(target, chunk, length);
            bridge->activity = now;
        }
        if (finished) bridge->streamFinished = 1;
        if (bridge->state == OGHysteriaBridgeWaiting && bridge->response.length) {
            int parsed = OGHysteriaParseResponse(bridge);
            if (parsed < 0) {
                OGHysteriaFinishBridge(client, bridge, 0);
                return;
            }
            if (parsed > 0) {
                bridge->state = OGHysteriaBridgeRelaying;
                bridge->result = 1;
                pthread_cond_broadcast(&client->changed);
            }
        }
        if (!length) break;
    }
    if (bridge->state == OGHysteriaBridgeWaiting && (bridge->streamFinished || OGHysteriaNow() - bridge->started > OGHysteriaResponseTimeout)) {
        OGHysteriaFinishBridge(client, bridge, 0);
        return;
    }
    while (bridge->toClient.length) {
        ssize_t sent = OGCoreSocketSend(bridge->fd, bridge->toClient.data, bridge->toClient.length);
        if (sent > 0) {
            OGQUICBufferConsume(&bridge->toClient, (size_t)sent);
            bridge->activity = now;
            continue;
        }
        if (sent < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR)) break;
        OGHysteriaFinishBridge(client, bridge, 1);
        return;
    }
    if (bridge->streamFinished && !bridge->toClient.length && !bridge->shutdownSent) {
        shutdown(bridge->fd, SHUT_WR);
        bridge->shutdownSent = 1;
    }
    int gone = bridge->shutdownSent && ((bridge->clientClosed && bridge->finQueued) || !OGQUICStreamExists(client->quic, bridge->stream));
    if (gone || (bridge->clientClosed && now - bridge->activity > OGHysteriaFarewellTimeout))
        OGHysteriaFinishBridge(client, bridge, 1);
}

static int OGHysteriaParseAddress(const char *address, size_t length, char *host, size_t hostCapacity, uint16_t *port)
{
    const char *colon = NULL;
    long value;
    char *end;
    for (size_t i = length; i > 0; i--) if (address[i - 1] == ':') {
        colon = address + i - 1;
        break;
    }
    if (!colon || colon == address) return 0;
    {
        const char *start = address, *stop = colon;
        size_t hostLength;
        char portText[8];
        size_t portLength = length - (size_t)(colon - address) - 1;
        if (*start == '[' && stop[-1] == ']') {
            start++;
            stop--;
        }
        hostLength = (size_t)(stop - start);
        if (!hostLength || hostLength >= hostCapacity || !portLength || portLength >= sizeof(portText)) return 0;
        memcpy(host, start, hostLength);
        host[hostLength] = 0;
        memcpy(portText, colon + 1, portLength);
        portText[portLength] = 0;
        value = strtol(portText, &end, 10);
        if (*end || value < 0 || value > 65535) return 0;
        *port = (uint16_t)value;
    }
    return 1;
}

static void OGHysteriaDeliver(OGHysteriaClient *client, uint32_t sessionID, const char *address, size_t addressLength, const uint8_t *payload, size_t length)
{
    uint8_t datagram[300 + 65536];
    char host[256];
    uint16_t port = 0;
    size_t header;
    for (OGHysteriaUDPSession *session = client->sessions; session; session = session->next) {
        if (session->id != sessionID) continue;
        if (!OGHysteriaParseAddress(address, addressLength, host, sizeof(host), &port) || length > OGHysteriaMessageLimit) return;
        header = OGCoreWriteSOCKSDatagramHeader(datagram, 300, host, port);
        if (!header) return;
        memcpy(datagram + header, payload, length);
        send(session->loopFd, datagram, header + length, 0);
        return;
    }
}

static void OGHysteriaHandleDatagram(OGHysteriaClient *client, const uint8_t *bytes, size_t length)
{
    uint32_t session;
    uint16_t packet;
    uint8_t fragment, count;
    size_t offset = 8;
    uint64_t addressLength, now;
    const char *address;
    OGHysteriaFragments *group = NULL, *oldest = NULL;
    if (length < 8) return;
    session = ((uint32_t)bytes[0] << 24) | ((uint32_t)bytes[1] << 16) | ((uint32_t)bytes[2] << 8) | bytes[3];
    packet = (uint16_t)((bytes[4] << 8) | bytes[5]);
    fragment = bytes[6];
    count = bytes[7];
    if (!OGHysteriaVarintRead(bytes, length, &offset, &addressLength) || addressLength >= 300 || offset + addressLength > length) return;
    address = (const char *)bytes + offset;
    offset += (size_t)addressLength;
    if (count <= 1) {
        OGHysteriaDeliver(client, session, address, (size_t)addressLength, bytes + offset, length - offset);
        return;
    }
    if (fragment >= count) return;
    now = OGHysteriaNow();
    for (int i = 0; i < OGHysteriaFragmentGroups; i++) {
        OGHysteriaFragments *candidate = &client->fragments[i];
        if (candidate->used && now - candidate->time > OGHysteriaFragmentTimeout) OGHysteriaClearFragments(candidate);
        if (candidate->used && candidate->session == session && candidate->packet == packet) group = candidate;
        if (!oldest || !candidate->used || (oldest->used && candidate->time < oldest->time)) oldest = candidate;
    }
    if (group && group->count != count) {
        OGHysteriaClearFragments(group);
        oldest = group;
        group = NULL;
    }
    if (!group) {
        group = oldest;
        OGHysteriaClearFragments(group);
        group->parts = calloc(count, sizeof(OGQUICBuffer));
        if (!group->parts) return;
        group->used = 1;
        group->session = session;
        group->packet = packet;
        group->count = count;
        group->time = now;
        group->addressLength = (size_t)addressLength;
        memcpy(group->address, address, (size_t)addressLength);
    }
    if (group->present[fragment]) return;
    if (group->length + (length - offset) > OGHysteriaMessageLimit || !OGQUICBufferAppend(&group->parts[fragment], bytes + offset, length - offset)) {
        OGHysteriaClearFragments(group);
        return;
    }
    group->length += length - offset;
    group->present[fragment] = 1;
    if (++group->received == group->count) {
        OGQUICBuffer joined = {0};
        int ok = 1;
        for (int j = 0; j < group->count && ok; j++) ok = OGQUICBufferAppend(&joined, group->parts[j].data, group->parts[j].length);
        if (ok) OGHysteriaDeliver(client, session, group->address, group->addressLength, joined.data, joined.length);
        OGQUICBufferFree(&joined);
        OGHysteriaClearFragments(group);
    }
}

static void OGHysteriaSendOutgoing(OGHysteriaClient *client)
{
    size_t maximum = OGQUICDatagramMaximum(client->quic);
    uint64_t now = OGHysteriaNow();
    while (client->outgoing) {
        OGHysteriaOutgoing *message = client->outgoing;
        uint8_t datagram[OGQUICDatagramLimit];
        size_t header = 8 + OGHysteriaVarintLength(message->addressLength) + message->addressLength;
        size_t chunk = maximum > header ? maximum - header : 0;
        size_t count = chunk ? (message->length + chunk - 1) / chunk : 0;
        int stale = now > message->time && now - message->time > OGHysteriaOutgoingTimeout;
        if (!message->length) count = 1;
        if (!stale && chunk && count <= OGHysteriaFragmentLimit && OGQUICDatagramRoom(client->quic) < count && OGQUICDatagramsQueued(client->quic)) return;
        client->outgoing = message->next;
        if (!client->outgoing) client->outgoingTail = NULL;
        client->outgoingCount--;
        if (!stale && chunk && count <= OGHysteriaFragmentLimit && OGQUICDatagramRoom(client->quic) >= count && maximum <= sizeof(datagram)) {
            for (size_t index = 0; index < count; index++) {
                size_t offset = 0, part = message->length - index * chunk < chunk ? message->length - index * chunk : chunk;
                datagram[offset++] = (uint8_t)(message->session >> 24);
                datagram[offset++] = (uint8_t)(message->session >> 16);
                datagram[offset++] = (uint8_t)(message->session >> 8);
                datagram[offset++] = (uint8_t)message->session;
                datagram[offset++] = (uint8_t)(message->packet >> 8);
                datagram[offset++] = (uint8_t)message->packet;
                datagram[offset++] = (uint8_t)index;
                datagram[offset++] = (uint8_t)count;
                offset += OGHysteriaVarintWrite(datagram + offset, message->addressLength);
                memcpy(datagram + offset, message->address, message->addressLength);
                offset += message->addressLength;
                memcpy(datagram + offset, message->payload + index * chunk, part);
                OGQUICDatagramSend(client->quic, datagram, offset + part);
            }
        }
        free(message);
    }
}

static void OGHysteriaServicePeerStreams(OGHysteriaClient *client)
{
    int64_t peer;
    uint8_t discard[2048];
    while ((peer = OGQUICStreamAccept(client->quic)) >= 0)
        if (client->peerStreamCount < OGHysteriaPeerStreamLimit) client->peerStreams[client->peerStreamCount++] = peer;
    for (size_t i = 0; i < client->peerStreamCount; ) {
        int finished = 0;
        while (OGQUICStreamRead(client->quic, client->peerStreams[i], discard, sizeof(discard), &finished) > 0) {}
        if (finished && !OGQUICStreamExists(client->quic, client->peerStreams[i])) {
            client->peerStreams[i] = client->peerStreams[--client->peerStreamCount];
            continue;
        }
        i++;
    }
}

static void *OGHysteriaLoop(void *context)
{
    OGHysteriaClient *client = context;
    struct pollfd *items = NULL;
    size_t capacity = 0;
    pthread_mutex_lock(&client->lock);
    while (client->alive) {
        size_t count = 2, index;
        uint64_t now = OGHysteriaNow(), timeout;
        int wait;
        uint8_t datagram[2048];
        size_t datagramLength;
        if (client->closing && OGQUICConnectionState(client->quic) != OGQUICStateClosed) OGQUICConnectionClose(client->quic, 0x100, "");
        OGHysteriaHop(client, now);
        OGHysteriaSendOutgoing(client);
        while ((datagramLength = OGQUICDatagramReceive(client->quic, datagram, sizeof(datagram))) > 0) OGHysteriaHandleDatagram(client, datagram, datagramLength);
        OGHysteriaServicePeerStreams(client);
        for (OGHysteriaBridge *bridge = client->bridges, *next; bridge; bridge = next) {
            next = bridge->next;
            OGHysteriaServiceBridge(client, bridge, 0);
        }
        OGHysteriaFlush(client);
        while (client->outgoing && !OGQUICDatagramsQueued(client->quic) && OGQUICConnectionState(client->quic) == OGQUICStateEstablished) {
            OGHysteriaSendOutgoing(client);
            OGHysteriaFlush(client);
        }
        if (OGQUICConnectionState(client->quic) == OGQUICStateClosed) break;
        if (client->bridges || client->sessions) client->idleSince = now;
        else if (now - client->idleSince > OGHysteriaIdleTimeout) {
            OGQUICConnectionClose(client->quic, 0x100, "");
            OGHysteriaFlush(client);
            break;
        }
        for (OGHysteriaBridge *bridge = client->bridges; bridge; bridge = bridge->next) count++;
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
        index = 2;
        for (OGHysteriaBridge *bridge = client->bridges; bridge; bridge = bridge->next) {
            short events = (short)((!bridge->clientClosed && bridge->pending.length < OGHysteriaBufferLimit && bridge->state != OGHysteriaBridgeNew ? POLLIN : 0) |
                (bridge->toClient.length ? POLLOUT : 0));
            if (!events) continue;
            items[index].fd = bridge->fd;
            items[index].events = events;
            index++;
        }
        count = index;
        for (size_t i = 0; i < count; i++) items[i].revents = 0;
        timeout = OGQUICConnectionTimeout(client->quic);
        now = OGHysteriaNow();
        wait = timeout <= now ? 0 : timeout - now > 1000 ? 1000 : (int)(timeout - now);
        pthread_mutex_unlock(&client->lock);
        poll(items, (nfds_t)count, wait);
        pthread_mutex_lock(&client->lock);
        if (items[1].revents) {
            uint8_t drain[64];
            while (read(client->wake[0], drain, sizeof(drain)) > 0) {}
        }
        if (items[0].revents) OGHysteriaReceive(client);
        if (OGQUICConnectionTimeout(client->quic) <= OGHysteriaNow()) OGQUICConnectionHandleTimeout(client->quic, OGHysteriaNow());
        for (OGHysteriaBridge *bridge = client->bridges, *next; bridge; bridge = next) {
            short revents = 0;
            next = bridge->next;
            for (size_t i = 2; i < count; i++) if (items[i].fd == bridge->fd) revents = items[i].revents;
            if (revents) OGHysteriaServiceBridge(client, bridge, revents);
        }
    }
    client->alive = 0;
    while (client->bridges) OGHysteriaFinishBridge(client, client->bridges, 0);
    for (OGHysteriaUDPSession *session = client->sessions; session; session = session->next) {
        if (session->loopFd >= 0) shutdown(session->loopFd, SHUT_RDWR);
    }
    pthread_cond_broadcast(&client->changed);
    pthread_mutex_unlock(&client->lock);
    free(items);
    OGHysteriaClientRelease(client);
    return NULL;
}

OGHysteriaClient *OGHysteriaClientCreate(const OGHysteriaOptions *options, OGHysteriaCertificate *certificate, char *error, size_t errorCapacity)
{
    OGHysteriaClient *client = calloc(1, sizeof(*client));
    pthread_t thread;
    pthread_attr_t attributes;
    if (!client) return NULL;
    client->options = *options;
    client->options.trustedCertificates = NULL;
    if (!client->options.fragmentMinimum) client->options.fragmentMinimum = OGHysteriaFragmentDefaultMinimum;
    if (!client->options.fragmentMaximum) client->options.fragmentMaximum = OGHysteriaFragmentDefaultMaximum;
    if (client->options.fragmentMaximum > OGHysteriaPacketLimit) client->options.fragmentMaximum = OGHysteriaPacketLimit;
    client->options.uploadRate = OGHysteriaClampRate(options->uploadRate);
    client->options.downloadRate = OGHysteriaClampRate(options->downloadRate);
    client->socket = -1;
    client->wake[0] = client->wake[1] = -1;
    client->references = 1;
    client->nextSession = arc4random();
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
        OGHysteriaDestroy(client);
        return NULL;
    }
    fcntl(client->wake[0], F_SETFL, fcntl(client->wake[0], F_GETFL, 0) | O_NONBLOCK);
    fcntl(client->wake[1], F_SETFL, fcntl(client->wake[1], F_GETFL, 0) | O_NONBLOCK);
    int connected = OGHysteriaConnect(client, error, errorCapacity);
    if (certificate) {
        memset(certificate, 0, sizeof(*certificate));
        certificate->observed = client->quic && OGQUICConnectionPeerCertificateHash(client->quic, certificate->certificate);
        certificate->changed = client->quic && OGQUICConnectionCertificateChanged(client->quic);
    }
    if (!connected) {
        OGHysteriaDestroy(client);
        return NULL;
    }
    client->alive = 1;
    client->idleSince = OGHysteriaNow();
    client->nextHop = client->idleSince + OGHysteriaHopDelay(client);
    client->references++;
    pthread_attr_init(&attributes);
    pthread_attr_setdetachstate(&attributes, PTHREAD_CREATE_DETACHED);
    if (pthread_create(&thread, &attributes, OGHysteriaLoop, client) != 0) {
        pthread_attr_destroy(&attributes);
        snprintf(error, errorCapacity, "pthread_create() failed");
        client->references = 1;
        OGHysteriaDestroy(client);
        return NULL;
    }
    pthread_attr_destroy(&attributes);
    return client;
}

OGHysteriaBridge *OGHysteriaTCPStart(OGHysteriaClient *client, int fd, const char *host, uint16_t port, const uint8_t *initial, size_t initialLength)
{
    OGHysteriaBridge *bridge = calloc(1, sizeof(*bridge));
    uint8_t header[8 + 300 + 8 + 64];
    char address[300];
    size_t offset = 0, addressLength, paddingLength = 32 + arc4random() % 32;
    int flags = fcntl(fd, F_GETFL, 0);
    if (!bridge) return NULL;
    addressLength = (size_t)snprintf(address, sizeof(address), strchr(host, ':') ? "[%s]:%u" : "%s:%u", host, (unsigned)port);
    if (addressLength >= sizeof(address) || flags < 0 || fcntl(fd, F_SETFL, flags | O_NONBLOCK) < 0) {
        free(bridge);
        return NULL;
    }
    offset += OGHysteriaVarintWrite(header + offset, 0x401);
    offset += OGHysteriaVarintWrite(header + offset, addressLength);
    memcpy(header + offset, address, addressLength);
    offset += addressLength;
    offset += OGHysteriaVarintWrite(header + offset, paddingLength);
    OGHysteriaRandom(header + offset, paddingLength);
    offset += paddingLength;
    if (!OGQUICBufferAppend(&bridge->pending, header, offset) || !OGQUICBufferAppend(&bridge->pending, initial, initialLength)) {
        OGQUICBufferFree(&bridge->pending);
        free(bridge);
        return NULL;
    }
    bridge->client = client;
    bridge->fd = fd;
    bridge->stream = -1;
    bridge->started = OGHysteriaNow();
    bridge->activity = bridge->started;
    pthread_mutex_lock(&client->lock);
    if (!client->alive || client->closing) {
        pthread_mutex_unlock(&client->lock);
        fcntl(fd, F_SETFL, flags);
        OGQUICBufferFree(&bridge->pending);
        free(bridge);
        return NULL;
    }
    client->references++;
    bridge->next = client->bridges;
    client->bridges = bridge;
    OGHysteriaWake(client);
    pthread_mutex_unlock(&client->lock);
    return bridge;
}

void OGHysteriaTCPCancel(OGHysteriaBridge *bridge)
{
    OGHysteriaClient *client = bridge->client;
    pthread_mutex_lock(&client->lock);
    bridge->cancelled = 1;
    OGHysteriaWake(client);
    pthread_mutex_unlock(&client->lock);
}

int OGHysteriaTCPWait(OGHysteriaBridge *bridge)
{
    OGHysteriaClient *client = bridge->client;
    int result;
    pthread_mutex_lock(&client->lock);
    while (!bridge->done) pthread_cond_wait(&client->changed, &client->lock);
    result = bridge->result;
    pthread_mutex_unlock(&client->lock);
    free(bridge);
    OGHysteriaClientRelease(client);
    return result;
}

OGHysteriaUDPSession *OGHysteriaUDPOpen(OGHysteriaClient *client)
{
    OGHysteriaUDPSession *session = calloc(1, sizeof(*session));
    int pair[2];
    if (!session) return NULL;
    if (socketpair(AF_UNIX, SOCK_DGRAM, 0, pair) != 0) {
        free(session);
        return NULL;
    }
    fcntl(pair[0], F_SETFL, fcntl(pair[0], F_GETFL, 0) | O_NONBLOCK);
    OGCoreSocketPrepare(pair[0]);
    OGHysteriaGrowBuffer(pair[0], SO_SNDBUF, OGHysteriaDatagramBuffer, 16384);
    OGHysteriaGrowBuffer(pair[1], SO_RCVBUF, OGHysteriaDatagramBuffer, 16384);
    session->loopFd = pair[0];
    session->callerFd = pair[1];
    session->client = client;
    pthread_mutex_lock(&client->lock);
    if (!client->alive || client->closing || !client->udpSupported) {
        pthread_mutex_unlock(&client->lock);
        close(pair[0]);
        close(pair[1]);
        free(session);
        return NULL;
    }
    client->references++;
    session->id = ++client->nextSession;
    session->next = client->sessions;
    client->sessions = session;
    pthread_mutex_unlock(&client->lock);
    return session;
}

int OGHysteriaUDPDescriptor(OGHysteriaUDPSession *session)
{
    return session->callerFd;
}

int OGHysteriaUDPSend(OGHysteriaUDPSession *session, const char *host, uint16_t port, const uint8_t *payload, size_t length)
{
    OGHysteriaClient *client = session->client;
    OGHysteriaOutgoing *message = length <= OGHysteriaMessageLimit ? malloc(sizeof(OGHysteriaOutgoing) + length) : NULL;
    int addressLength, alive;
    if (!message) return 0;
    addressLength = snprintf(message->address, sizeof(message->address), strchr(host, ':') ? "[%s]:%u" : "%s:%u", host, (unsigned)port);
    if (addressLength < 0 || (size_t)addressLength >= sizeof(message->address)) {
        free(message);
        return 0;
    }
    message->addressLength = (size_t)addressLength;
    message->length = length;
    message->session = session->id;
    message->next = NULL;
    if (length) memcpy(message->payload, payload, length);
    pthread_mutex_lock(&client->lock);
    if (!client->alive || client->outgoingCount >= OGHysteriaOutgoingLimit) {
        alive = client->alive;
        pthread_mutex_unlock(&client->lock);
        free(message);
        return alive;
    }
    message->packet = client->nextPacket++;
    message->time = OGHysteriaNow();
    if (client->outgoingTail) client->outgoingTail->next = message;
    else client->outgoing = message;
    client->outgoingTail = message;
    client->outgoingCount++;
    OGHysteriaWake(client);
    pthread_mutex_unlock(&client->lock);
    return 1;
}

void OGHysteriaUDPClose(OGHysteriaUDPSession *session)
{
    OGHysteriaClient *client = session->client;
    OGHysteriaUDPSession **link;
    pthread_mutex_lock(&client->lock);
    link = &client->sessions;
    while (*link && *link != session) link = &(*link)->next;
    if (*link) *link = session->next;
    close(session->loopFd);
    pthread_mutex_unlock(&client->lock);
    close(session->callerFd);
    free(session);
    OGHysteriaClientRelease(client);
}
