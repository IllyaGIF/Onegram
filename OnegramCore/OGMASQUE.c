#include "OGMASQUE.h"
#include "OGCoreH2.h"
#include "OGCoreQPACK.h"
#include "OGCoreQUIC.h"
#include "OGCoreQUICTLS.h"
#include "OGCoreSocket.h"
#include "OGCoreStream.h"
#include "OGCoreTLS.h"

#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <poll.h>
#include <pthread.h>
#include <stdarg.h>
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
    OGMASQUEOutgoingLimit = 512,
    OGMASQUEPeerStreamLimit = 16,
    OGMASQUEFrameLimit = 65536,
    OGMASQUEPacketCapacity = 2048,
    OGMASQUETunnelMTU = 1280,
    OGMASQUEMinimumMTU = 576
};

enum {
    OGMASQUEFrameData = 0x00,
    OGMASQUEFrameHeaders = 0x01,
    OGMASQUEFrameSettings = 0x04,
    OGMASQUEStreamControl = 0x00,
    OGMASQUESettingDatagram = 0x33,
    OGMASQUESettingDatagramDraft = 0x276,
    OGMASQUECapsuleDatagram = 0x00,
    OGMASQUEErrorNone = 0x100,
    OGMASQUEErrorStreamCreation = 0x103
};

static unsigned int OGMASQUEConnectSeconds(const OGMASQUEOptions *options)
{
    return options->connectSeconds >= 4 && options->connectSeconds <= 10 ? options->connectSeconds : 10;
}
static const uint64_t OGMASQUEIdleTimeout = 30000;
static const uint64_t OGMASQUEKeepAliveInterval = 10000;
static const uint64_t OGMASQUEPingInterval = 15000;
static const int64_t OGMASQUEPingTimeout = 20000;
static const int OGMASQUEPollInterval = 250;

typedef struct OGMASQUEPacket {
    struct OGMASQUEPacket *next;
    size_t length;
    uint8_t bytes[1];
} OGMASQUEPacket;

typedef struct {
    int64_t id;
    int typed;
    uint64_t type;
    OGQUICBuffer buffer;
} OGMASQUEPeerStream;

struct OGMASQUEClient {
    OGMASQUETransport transport;
    OGMASQUEPacketHandler handler;
    void *context;
    pthread_mutex_t lock;
    pthread_t thread;
    int threadStarted;
    int wake[2];
    volatile int alive;
    volatile int closing;
    char failure[192];
    OGMASQUEFailure failureKind;
    OGMASQUEPacket *outgoing;
    OGMASQUEPacket **outgoingTail;
    size_t outgoingCount;
    size_t packetLimit;
    int socket;
    OGQUICConnection *quic;
    int64_t requestStream;
    uint64_t quarterStreamID;
    OGQUICBuffer response;
    int responseStatus;
    int settingsReceived;
    int datagramsAccepted;
    OGMASQUEPeerStream peerStreams[OGMASQUEPeerStreamLimit];
    size_t peerStreamCount;
    OGCoreTLS *tls;
    OGCoreH2Connection *h2;
    int32_t h2Stream;
    OGQUICBuffer capsules;
};

static uint64_t OGMASQUENow(void)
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

static size_t OGMASQUEVarintLength(uint64_t value)
{
    return value < 64 ? 1 : value < 16384 ? 2 : value < 1073741824 ? 4 : 8;
}

static size_t OGMASQUEVarintWrite(uint8_t *out, uint64_t value)
{
    size_t length = OGMASQUEVarintLength(value);
    uint8_t prefix = length == 1 ? 0 : length == 2 ? 0x40 : length == 4 ? 0x80 : 0xc0;
    for (size_t i = 0; i < length; i++) out[i] = (uint8_t)(value >> (8 * (length - 1 - i)));
    out[0] |= prefix;
    return length;
}

static int OGMASQUEVarintRead(const uint8_t *bytes, size_t length, size_t *offset, uint64_t *value)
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

static void OGMASQUESetFailure(OGMASQUEClient *client, OGMASQUEFailure kind, const char *format, ...)
{
    va_list arguments;
    pthread_mutex_lock(&client->lock);
    if (!client->failure[0]) {
        client->failureKind = kind;
        va_start(arguments, format);
        vsnprintf(client->failure, sizeof(client->failure), format, arguments);
        va_end(arguments);
    }
    pthread_mutex_unlock(&client->lock);
}

static void OGMASQUEWake(OGMASQUEClient *client)
{
    uint8_t byte = 1;
    if (client->wake[1] >= 0 && write(client->wake[1], &byte, 1) < 0) {}
}

static void OGMASQUEDrainWake(OGMASQUEClient *client)
{
    uint8_t buffer[64];
    while (read(client->wake[0], buffer, sizeof(buffer)) > 0) {}
}

static OGMASQUEPacket *OGMASQUETakeOutgoing(OGMASQUEClient *client)
{
    OGMASQUEPacket *packets;
    pthread_mutex_lock(&client->lock);
    packets = client->outgoing;
    client->outgoing = NULL;
    client->outgoingTail = &client->outgoing;
    client->outgoingCount = 0;
    pthread_mutex_unlock(&client->lock);
    return packets;
}

static void OGMASQUEFreePackets(OGMASQUEPacket *packets)
{
    while (packets) {
        OGMASQUEPacket *next = packets->next;
        free(packets);
        packets = next;
    }
}

static int OGMASQUERejectedAlert(uint64_t alert)
{
    return alert == 42 || alert == 43 || alert == 44 || alert == 45 || alert == 46 || alert == 48 || alert == 49 || alert == 116;
}

static void OGMASQUEFlushHTTP3(OGMASQUEClient *client)
{
    uint8_t packet[OGQUICDatagramLimit];
    size_t length;
    while ((length = OGQUICConnectionSend(client->quic, packet, sizeof(packet), OGMASQUENow())) > 0)
        OGCoreSocketSend(client->socket, packet, length);
}

static void OGMASQUEReceiveHTTP3(OGMASQUEClient *client)
{
    uint8_t packet[OGMASQUEPacketCapacity];
    for (int burst = 0; burst < 256; burst++) {
        ssize_t length = recv(client->socket, packet, sizeof(packet), 0);
        if (length <= 0) return;
        OGQUICConnectionReceive(client->quic, packet, (size_t)length, OGMASQUENow());
    }
}

static void OGMASQUEPumpHTTP3(OGMASQUEClient *client, int waitMilliseconds)
{
    struct pollfd items[2];
    uint64_t now = OGMASQUENow(), timeout = OGQUICConnectionTimeout(client->quic);
    int wait = waitMilliseconds;
    if (timeout <= now) wait = 0;
    else if (timeout - now < (uint64_t)wait) wait = (int)(timeout - now);
    OGMASQUEFlushHTTP3(client);
    items[0].fd = client->socket;
    items[0].events = POLLIN;
    items[0].revents = 0;
    items[1].fd = client->wake[0];
    items[1].events = POLLIN;
    items[1].revents = 0;
    if (poll(items, 2, wait) > 0) {
        if (items[0].revents) OGMASQUEReceiveHTTP3(client);
        if (items[1].revents) OGMASQUEDrainWake(client);
    }
    if (OGQUICConnectionTimeout(client->quic) <= OGMASQUENow()) OGQUICConnectionHandleTimeout(client->quic, OGMASQUENow());
    OGMASQUEFlushHTTP3(client);
}

static int OGMASQUEQUICRejected(OGMASQUEClient *client)
{
    uint64_t code = 0;
    return OGQUICConnectionPeerCloseError(client->quic, &code) && code >= 0x100 && code <= 0x1ff && OGMASQUERejectedAlert(code - 0x100);
}

static OGMASQUEFailure OGMASQUEDescribeQUIC(OGMASQUEClient *client, const char *fallback, char *error, size_t errorCapacity)
{
    const char *reason = OGQUICConnectionError(client->quic);
    snprintf(error, errorCapacity, "%s", reason ? reason : fallback);
    return OGMASQUEQUICRejected(client) ? OGMASQUEFailureRejected : OGMASQUEFailureHandshake;
}

static void OGMASQUEApplySettings(OGMASQUEClient *client, const uint8_t *payload, size_t length)
{
    size_t offset = 0;
    uint64_t identifier, value;
    while (OGMASQUEVarintRead(payload, length, &offset, &identifier) && OGMASQUEVarintRead(payload, length, &offset, &value)) {
        if ((identifier == OGMASQUESettingDatagram || identifier == OGMASQUESettingDatagramDraft) && value == 1) client->datagramsAccepted = 1;
    }
    client->settingsReceived = 1;
}

static int OGMASQUEParseControl(OGMASQUEClient *client, OGMASQUEPeerStream *stream)
{
    for (;;) {
        size_t offset = 0;
        uint64_t type, size;
        if (!OGMASQUEVarintRead(stream->buffer.data, stream->buffer.length, &offset, &type) ||
            !OGMASQUEVarintRead(stream->buffer.data, stream->buffer.length, &offset, &size)) return 1;
        if (size > OGMASQUEFrameLimit) {
            OGMASQUESetFailure(client, OGMASQUEFailureProtocol, "сервер прислал слишком большой кадр HTTP/3");
            return 0;
        }
        if (offset + size > stream->buffer.length) return 1;
        if (type == OGMASQUEFrameSettings) OGMASQUEApplySettings(client, stream->buffer.data + offset, (size_t)size);
        OGQUICBufferConsume(&stream->buffer, offset + (size_t)size);
    }
}

static int OGMASQUEResponseHeader(void *context, const char *name, const char *value)
{
    OGMASQUEClient *client = context;
    if (!strcmp(name, ":status")) client->responseStatus = atoi(value);
    return 1;
}

static int OGMASQUEParseResponse(OGMASQUEClient *client)
{
    while (!client->responseStatus) {
        size_t offset = 0;
        uint64_t type, size;
        if (!OGMASQUEVarintRead(client->response.data, client->response.length, &offset, &type) ||
            !OGMASQUEVarintRead(client->response.data, client->response.length, &offset, &size)) return 1;
        if (size > OGMASQUEFrameLimit) {
            OGMASQUESetFailure(client, OGMASQUEFailureProtocol, "сервер прислал слишком большой ответ HTTP/3");
            return 0;
        }
        if (offset + size > client->response.length) return 1;
        if (type == OGMASQUEFrameHeaders && !OGQPACKDecode(client->response.data + offset, (size_t)size, OGMASQUEResponseHeader, client)) {
            OGMASQUESetFailure(client, OGMASQUEFailureProtocol, "не удалось разобрать ответ HTTP/3");
            return 0;
        }
        OGQUICBufferConsume(&client->response, offset + (size_t)size);
    }
    OGQUICBufferFree(&client->response);
    return 1;
}

static int OGMASQUEServiceHTTP3(OGMASQUEClient *client)
{
    uint8_t chunk[4096];
    size_t length;
    int64_t peer;
    int finished;
    while ((peer = OGQUICStreamAccept(client->quic)) >= 0) {
        if ((peer & 2) && client->peerStreamCount < OGMASQUEPeerStreamLimit) {
            OGMASQUEPeerStream *stream = &client->peerStreams[client->peerStreamCount++];
            memset(stream, 0, sizeof(*stream));
            stream->id = peer;
        } else {
            OGQUICStreamReset(client->quic, peer, OGMASQUEErrorStreamCreation);
        }
    }
    for (size_t i = 0; i < client->peerStreamCount; i++) {
        OGMASQUEPeerStream *stream = &client->peerStreams[i];
        int control = !stream->typed || stream->type == OGMASQUEStreamControl;
        finished = 0;
        while ((length = OGQUICStreamRead(client->quic, stream->id, chunk, sizeof(chunk), &finished)) > 0) {
            if (control && !OGQUICBufferAppend(&stream->buffer, chunk, length)) {
                OGMASQUESetFailure(client, OGMASQUEFailureProtocol, "не хватает памяти для потока HTTP/3");
                return 0;
            }
        }
        if (!stream->typed) {
            size_t offset = 0;
            if (OGMASQUEVarintRead(stream->buffer.data, stream->buffer.length, &offset, &stream->type)) {
                stream->typed = 1;
                OGQUICBufferConsume(&stream->buffer, offset);
                if (stream->type != OGMASQUEStreamControl) OGQUICBufferFree(&stream->buffer);
            }
        }
        if (stream->typed && stream->type == OGMASQUEStreamControl) {
            if (!OGMASQUEParseControl(client, stream)) return 0;
            if (finished) {
                OGMASQUESetFailure(client, OGMASQUEFailureProtocol, "сервер закрыл управляющий поток HTTP/3");
                return 0;
            }
        }
    }
    finished = 0;
    while ((length = OGQUICStreamRead(client->quic, client->requestStream, chunk, sizeof(chunk), &finished)) > 0) {
        if (!client->responseStatus && !OGQUICBufferAppend(&client->response, chunk, length)) {
            OGMASQUESetFailure(client, OGMASQUEFailureProtocol, "не хватает памяти для ответа HTTP/3");
            return 0;
        }
    }
    if (!client->responseStatus && !OGMASQUEParseResponse(client)) return 0;
    if (finished) {
        OGMASQUESetFailure(client, OGMASQUEFailureNetwork, "сервер закрыл туннель");
        return 0;
    }
    return 1;
}

static void OGMASQUEDeliverHTTP3(OGMASQUEClient *client)
{
    uint8_t datagram[OGMASQUEPacketCapacity];
    size_t length;
    while ((length = OGQUICDatagramReceive(client->quic, datagram, sizeof(datagram))) > 0) {
        size_t offset = 0;
        uint64_t quarter, context;
        if (!OGMASQUEVarintRead(datagram, length, &offset, &quarter) || quarter != client->quarterStreamID) continue;
        if (!OGMASQUEVarintRead(datagram, length, &offset, &context) || context != 0 || offset >= length) continue;
        client->handler(client->context, datagram + offset, length - offset);
    }
}

static void OGMASQUESendHTTP3(OGMASQUEClient *client)
{
    uint8_t datagram[OGMASQUEPacketCapacity];
    OGMASQUEPacket *packets = OGMASQUETakeOutgoing(client);
    while (packets) {
        OGMASQUEPacket *next = packets->next;
        size_t length = OGMASQUEVarintWrite(datagram, client->quarterStreamID);
        datagram[length++] = 0;
        if (length + packets->length <= sizeof(datagram)) {
            memcpy(datagram + length, packets->bytes, packets->length);
            OGQUICDatagramSend(client->quic, datagram, length + packets->length);
        }
        free(packets);
        packets = next;
    }
}

static int OGMASQUEWriteRequestHTTP3(OGMASQUEClient *client, const char *authority)
{
    uint8_t block[600], frame[640];
    size_t length = 0, frameLength = 0;
    if (strlen(authority) > 255) return 0;
    block[length++] = 0;
    block[length++] = 0;
    length += OGQPACKIndexed(block + length, 15);
    length += OGQPACKLiteral(block + length, ":protocol", "cf-connect-ip");
    length += OGQPACKIndexed(block + length, 23);
    length += OGQPACKNameReference(block + length, 0, authority);
    length += OGQPACKIndexed(block + length, 1);
    length += OGQPACKLiteral(block + length, "capsule-protocol", "?1");
    frameLength += OGMASQUEVarintWrite(frame, OGMASQUEFrameHeaders);
    frameLength += OGMASQUEVarintWrite(frame + frameLength, length);
    memcpy(frame + frameLength, block, length);
    frameLength += length;
    return OGQUICStreamWrite(client->quic, client->requestStream, frame, frameLength, 0) == frameLength;
}

static size_t OGMASQUEWriteSettingsHTTP3(uint8_t *out)
{
    uint8_t payload[16];
    size_t payloadLength = 0, length = 0;
    payloadLength += OGMASQUEVarintWrite(payload + payloadLength, OGMASQUESettingDatagram);
    payloadLength += OGMASQUEVarintWrite(payload + payloadLength, 1);
    payloadLength += OGMASQUEVarintWrite(payload + payloadLength, OGMASQUESettingDatagramDraft);
    payloadLength += OGMASQUEVarintWrite(payload + payloadLength, 1);
    length += OGMASQUEVarintWrite(out + length, OGMASQUEStreamControl);
    length += OGMASQUEVarintWrite(out + length, OGMASQUEFrameSettings);
    length += OGMASQUEVarintWrite(out + length, payloadLength);
    memcpy(out + length, payload, payloadLength);
    return length + payloadLength;
}

static int OGMASQUEOpenSocketHTTP3(OGMASQUEClient *client, const OGMASQUEOptions *options, char *error, size_t errorCapacity)
{
    OGCoreSocketAddress addresses[OGCoreSocketAddressLimit];
    int count = OGCoreSocketResolve(options->host, options->port, 5.0, addresses, OGCoreSocketAddressLimit, NULL);
    if (!count) {
        snprintf(error, errorCapacity, "не удалось найти адрес %s", options->host);
        return 0;
    }
    for (int i = 0; i < count && client->socket < 0; i++) {
        int fd = socket(addresses[i].storage.ss_family, SOCK_DGRAM, IPPROTO_UDP);
        int flags;
        if (fd < 0) continue;
        flags = fcntl(fd, F_GETFL, 0);
        if (OGCoreSocketPrepare(fd) < 0 || flags < 0 || fcntl(fd, F_SETFL, flags | O_NONBLOCK) < 0 ||
            connect(fd, (struct sockaddr *)&addresses[i].storage, addresses[i].length) != 0) {
            close(fd);
            continue;
        }
        client->socket = fd;
    }
    if (client->socket < 0) {
        snprintf(error, errorCapacity, "не удалось открыть UDP-сокет до %s", options->host);
        return 0;
    }
    return 1;
}

static int OGMASQUEConnectHTTP3(OGMASQUEClient *client, const OGMASQUEOptions *options, OGMASQUEFailure *failure, char *error, size_t errorCapacity)
{
    OGQUICOptions quic;
    uint8_t settings[32];
    size_t settingsLength, maximum, overhead;
    uint64_t deadline;
    int64_t control;
    *failure = OGMASQUEFailureNetwork;
    if (!OGMASQUEOpenSocketHTTP3(client, options, error, errorCapacity)) return 0;
    memset(&quic, 0, sizeof(quic));
    quic.serverName = options->serverName;
    quic.alpn = "h3";
    quic.idleTimeout = OGMASQUEIdleTimeout;
    quic.keepAliveInterval = OGMASQUEKeepAliveInterval;
    quic.enableDatagrams = 1;
    quic.clientKey = options->clientKey;
    quic.clientCertificate = options->clientCertificate;
    quic.clientCertificateLength = options->clientCertificateLength;
    quic.peerPublicKey = options->peerPublicKey;
    quic.peerPublicKeyLength = options->peerPublicKeyLength;
    quic.offerSecp256r1 = 1;
    quic.connectionIDLength = 20;
    client->quic = OGQUICConnectionCreate(&quic, OGMASQUENow());
    if (!client->quic) {
        *failure = OGMASQUEFailureProtocol;
        snprintf(error, errorCapacity, "не удалось создать QUIC-соединение");
        return 0;
    }
    deadline = OGMASQUENow() + 1000 * OGMASQUEConnectSeconds(options);
    while (OGQUICConnectionState(client->quic) == OGQUICStateHandshaking && OGMASQUENow() < deadline && (!options->cancelled || !options->cancelled(options->context))) OGMASQUEPumpHTTP3(client, 50);
    if (OGQUICConnectionState(client->quic) != OGQUICStateEstablished) {
        *failure = OGMASQUEDescribeQUIC(client, "сервер не ответил на QUIC-рукопожатие", error, errorCapacity);
        return 0;
    }
    *failure = OGMASQUEFailureProtocol;
    settingsLength = OGMASQUEWriteSettingsHTTP3(settings);
    control = OGQUICStreamOpen(client->quic, 0);
    client->requestStream = OGQUICStreamOpen(client->quic, 1);
    if (control < 0 || client->requestStream < 0 || OGQUICStreamWrite(client->quic, control, settings, settingsLength, 0) != settingsLength) {
        snprintf(error, errorCapacity, "не удалось открыть потоки HTTP/3");
        return 0;
    }
    client->quarterStreamID = (uint64_t)client->requestStream / 4;
    while (OGQUICConnectionState(client->quic) == OGQUICStateEstablished && OGMASQUENow() < deadline && (!options->cancelled || !options->cancelled(options->context)) && !client->settingsReceived) {
        OGMASQUEPumpHTTP3(client, 50);
        if (!OGMASQUEServiceHTTP3(client)) break;
    }
    if (!client->settingsReceived) {
        if (client->failure[0]) {
            *failure = client->failureKind;
            snprintf(error, errorCapacity, "%s", client->failure);
        } else if (OGQUICConnectionState(client->quic) != OGQUICStateEstablished) *failure = OGMASQUEDescribeQUIC(client, "сервер закрыл соединение", error, errorCapacity);
        else snprintf(error, errorCapacity, "сервер не прислал настройки HTTP/3");
        return 0;
    }
    if (!client->datagramsAccepted) {
        snprintf(error, errorCapacity, "сервер не поддерживает HTTP-датаграммы");
        return 0;
    }
    if (!OGMASQUEWriteRequestHTTP3(client, options->authority)) {
        snprintf(error, errorCapacity, "не удалось отправить запрос CONNECT-IP");
        return 0;
    }
    while (OGQUICConnectionState(client->quic) == OGQUICStateEstablished && OGMASQUENow() < deadline && (!options->cancelled || !options->cancelled(options->context)) && !client->responseStatus) {
        OGMASQUEPumpHTTP3(client, 50);
        if (!OGMASQUEServiceHTTP3(client)) break;
    }
    if (!client->responseStatus) {
        if (client->failure[0]) {
            *failure = client->failureKind;
            snprintf(error, errorCapacity, "%s", client->failure);
        } else if (OGQUICConnectionState(client->quic) != OGQUICStateEstablished) *failure = OGMASQUEDescribeQUIC(client, "сервер закрыл соединение", error, errorCapacity);
        else snprintf(error, errorCapacity, "сервер не ответил на CONNECT-IP");
        return 0;
    }
    if (client->responseStatus < 200 || client->responseStatus > 299) {
        if (client->responseStatus == 401 || client->responseStatus == 403) *failure = OGMASQUEFailureRejected;
        snprintf(error, errorCapacity, "сервер отклонил CONNECT-IP (HTTP %d)", client->responseStatus);
        return 0;
    }
    maximum = OGQUICDatagramMaximum(client->quic);
    overhead = OGMASQUEVarintLength(client->quarterStreamID) + 1;
    client->packetLimit = maximum > overhead ? maximum - overhead : 0;
    if (client->packetLimit > OGMASQUETunnelMTU) client->packetLimit = OGMASQUETunnelMTU;
    if (client->packetLimit < OGMASQUEMinimumMTU) {
        snprintf(error, errorCapacity, "сервер разрешает слишком маленькие датаграммы (%lu байт)", (unsigned long)client->packetLimit);
        return 0;
    }
    OGMASQUEFlushHTTP3(client);
    return 1;
}

static ssize_t OGMASQUEStreamRead(void *context, uint8_t *bytes, size_t capacity)
{
    return OGCoreTLSRead(((OGMASQUEClient *)context)->tls, bytes, capacity);
}

static int OGMASQUEStreamWrite(void *context, const uint8_t *bytes, size_t length)
{
    return OGCoreTLSWrite(((OGMASQUEClient *)context)->tls, bytes, length);
}

static int OGMASQUEStreamPending(void *context)
{
    return OGCoreTLSPending(((OGMASQUEClient *)context)->tls);
}

static int OGMASQUEStreamDescriptor(void *context)
{
    return ((OGMASQUEClient *)context)->socket;
}

static int OGMASQUEPumpHTTP2(OGMASQUEClient *client, int waitMilliseconds)
{
    if (!OGCoreH2Pending(client->h2)) {
        struct pollfd items[2];
        int ready;
        items[0].fd = client->socket;
        items[0].events = POLLIN;
        items[0].revents = 0;
        items[1].fd = client->wake[0];
        items[1].events = POLLIN;
        items[1].revents = 0;
        ready = poll(items, 2, waitMilliseconds);
        if (ready > 0 && items[1].revents) OGMASQUEDrainWake(client);
        if (ready <= 0 || !items[0].revents) return 1;
    }
    do {
        int pumped = OGCoreH2Pump(client->h2);
        if (pumped == OGCoreStreamAgain) break;
        if (pumped <= 0) {
            int alert = OGCoreTLSPeerAlert(client->tls);
            if (alert > 0 && OGMASQUERejectedAlert((uint64_t)alert))
                OGMASQUESetFailure(client, OGMASQUEFailureRejected, "сервер отклонил ключ устройства (alert %d)", alert);
            else
                OGMASQUESetFailure(client, OGMASQUEFailureNetwork, "сервер закрыл HTTP/2-соединение");
            return 0;
        }
    } while (OGCoreH2Pending(client->h2));
    return 1;
}

static OGMASQUEFailure OGMASQUEDescribeTLS(const OGCoreTLSReport *report, char *error, size_t errorCapacity)
{
    OGMASQUEFailure failure = OGMASQUEFailureHandshake;
    if (report->status == OGCoreTLSStatusIO || report->status == OGCoreTLSStatusTimeout) failure = OGMASQUEFailureNetwork;
    if (report->status == OGCoreTLSStatusIdentity || (report->status == OGCoreTLSStatusAlert && report->alert >= 0 && OGMASQUERejectedAlert((uint64_t)report->alert)))
        failure = OGMASQUEFailureRejected;
    if (report->status == OGCoreTLSStatusAlert)
        snprintf(error, errorCapacity, "сервер прервал TLS-рукопожатие (alert %d)", report->alert);
    else if (report->status == OGCoreTLSStatusCertificate)
        snprintf(error, errorCapacity, "ключ сервера не совпадает с ожидаемым");
    else if (failure == OGMASQUEFailureNetwork)
        snprintf(error, errorCapacity, "сервер не ответил на TLS-рукопожатие");
    else
        snprintf(error, errorCapacity, "TLS-рукопожатие не удалось (статус %d)", (int)report->status);
    return failure;
}

static int OGMASQUEConnectHTTP2(OGMASQUEClient *client, const OGMASQUEOptions *options, OGMASQUEFailure *failure, char *error, size_t errorCapacity)
{
    static const char *const names[1] = {"h2"};
    OGCoreTLSOptions tlsOptions;
    OGCoreTLSReport report;
    OGCoreConnectFailure connectFailure = OGCoreConnectFailed;
    OGCoreStream stream;
    OGCoreH2Header headers[4];
    char authority[300];
    unsigned int seconds = OGMASQUEConnectSeconds(options);
    struct timeval timeout = {seconds, 0};
    uint64_t deadline;
    *failure = OGMASQUEFailureNetwork;
    deadline = OGMASQUENow() + 1000 * seconds;
    client->socket = OGCoreSocketConnectCancellable(options->host, options->port, seconds < 8 ? seconds : 8, &connectFailure, NULL, options->cancelled, options->context);
    if (client->socket < 0) {
        snprintf(error, errorCapacity, "не удалось подключиться к %s:%u", options->host, (unsigned)options->port);
        return 0;
    }
    setsockopt(client->socket, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout));
    memset(&tlsOptions, 0, sizeof(tlsOptions));
    tlsOptions.cancelled = options->cancelled;
    tlsOptions.cancelContext = options->context;
    tlsOptions.serverName = options->serverName;
    tlsOptions.names = names;
    tlsOptions.nameCount = 1;
    tlsOptions.profile = OGCoreTLSProfileChrome;
    uint64_t now = OGMASQUENow();
    tlsOptions.timeoutSeconds = now < deadline ? (int)((deadline - now + 999) / 1000) : 1;
    tlsOptions.clientKey = options->clientKey;
    tlsOptions.clientCertificate = options->clientCertificate;
    tlsOptions.clientCertificateLength = options->clientCertificateLength;
    tlsOptions.peerPublicKey = options->peerPublicKey;
    tlsOptions.peerPublicKeyLength = options->peerPublicKeyLength;
    client->tls = OGCoreTLSConnect(client->socket, &tlsOptions, &report);
    if (!client->tls) {
        *failure = OGMASQUEDescribeTLS(&report, error, errorCapacity);
        return 0;
    }
    *failure = OGMASQUEFailureProtocol;
    if (strcmp(report.name, "h2") != 0) {
        snprintf(error, errorCapacity, "сервер не согласовал HTTP/2");
        return 0;
    }
    stream.context = client;
    stream.read = OGMASQUEStreamRead;
    stream.write = OGMASQUEStreamWrite;
    stream.pending = OGMASQUEStreamPending;
    stream.descriptor = OGMASQUEStreamDescriptor;
    stream.close = NULL;
    client->h2 = OGCoreH2Create(&stream, 0);
    if (!client->h2) {
        snprintf(error, errorCapacity, "не удалось создать HTTP/2-соединение");
        return 0;
    }
    snprintf(authority, sizeof(authority), "%s:443", options->authority);
    headers[0].name = ":method";
    headers[0].value = "CONNECT";
    headers[1].name = ":authority";
    headers[1].value = authority;
    headers[2].name = "cf-connect-proto";
    headers[2].value = "cf-connect-ip";
    headers[3].name = "pq-enabled";
    headers[3].value = "false";
    client->h2Stream = OGCoreH2Request(client->h2, headers, 4, 0, 0);
    if (client->h2Stream < 0) {
        snprintf(error, errorCapacity, "не удалось отправить запрос CONNECT-IP");
        return 0;
    }
    now = OGMASQUENow();
    if (deadline < now + 1500) deadline = now + 1500;
    while (!OGCoreH2Status(client->h2, client->h2Stream) && !OGCoreH2Failed(client->h2) && OGMASQUENow() < deadline && (!options->cancelled || !options->cancelled(options->context))) {
        if (!OGMASQUEPumpHTTP2(client, 100)) break;
    }
    client->responseStatus = OGCoreH2Status(client->h2, client->h2Stream);
    if (!client->responseStatus) {
        if (client->failure[0]) *failure = client->failureKind;
        snprintf(error, errorCapacity, "%s", client->failure[0] ? client->failure : "сервер не ответил на CONNECT-IP");
        return 0;
    }
    if (client->responseStatus < 200 || client->responseStatus > 299) {
        if (client->responseStatus == 401 || client->responseStatus == 403) *failure = OGMASQUEFailureRejected;
        snprintf(error, errorCapacity, "сервер отклонил CONNECT-IP (HTTP %d)", client->responseStatus);
        return 0;
    }
    client->packetLimit = OGMASQUETunnelMTU;
    return 1;
}

static int OGMASQUEDeliverCapsules(OGMASQUEClient *client)
{
    size_t offset = 0;
    while (offset < client->capsules.length) {
        size_t cursor = offset;
        uint64_t type, size;
        if (!OGMASQUEVarintRead(client->capsules.data, client->capsules.length, &cursor, &type) ||
            !OGMASQUEVarintRead(client->capsules.data, client->capsules.length, &cursor, &size)) break;
        if (size > OGMASQUEFrameLimit) {
            OGMASQUESetFailure(client, OGMASQUEFailureProtocol, "сервер прислал слишком большую капсулу");
            return 0;
        }
        if (cursor + size > client->capsules.length) break;
        if (type == OGMASQUECapsuleDatagram && size) client->handler(client->context, client->capsules.data + cursor, (size_t)size);
        offset = cursor + (size_t)size;
    }
    OGQUICBufferConsume(&client->capsules, offset);
    return 1;
}

static int OGMASQUESendHTTP2(OGMASQUEClient *client)
{
    uint8_t frame[16 + OGMASQUEPacketCapacity];
    for (;;) {
        OGMASQUEPacket *packet;
        size_t length = 0;
        int sent;
        pthread_mutex_lock(&client->lock);
        packet = client->outgoing;
        if (packet) {
            size_t needed = OGMASQUEVarintLength(OGMASQUECapsuleDatagram) + OGMASQUEVarintLength(packet->length) + packet->length;
            if (OGCoreH2SendWindow(client->h2, client->h2Stream) < (int64_t)needed) {
                packet = NULL;
            } else {
                client->outgoing = packet->next;
                if (!client->outgoing) client->outgoingTail = &client->outgoing;
                client->outgoingCount--;
            }
        }
        pthread_mutex_unlock(&client->lock);
        if (!packet) return 1;
        length += OGMASQUEVarintWrite(frame + length, OGMASQUECapsuleDatagram);
        length += OGMASQUEVarintWrite(frame + length, packet->length);
        memcpy(frame + length, packet->bytes, packet->length);
        length += packet->length;
        free(packet);
        sent = OGCoreH2Send(client->h2, client->h2Stream, frame, length, 0);
        if (!sent) {
            OGMASQUESetFailure(client, OGMASQUEFailureNetwork, "не удалось отправить пакет через HTTP/2");
            return 0;
        }
    }
}

static int OGMASQUEStepHTTP2(OGMASQUEClient *client)
{
    uint8_t chunk[4096];
    ssize_t received;
    int64_t pingAge;
    if (!OGMASQUEPumpHTTP2(client, OGMASQUEPollInterval)) return 0;
    while ((received = OGCoreH2Receive(client->h2, client->h2Stream, chunk, sizeof(chunk))) > 0) {
        if (!OGQUICBufferAppend(&client->capsules, chunk, (size_t)received)) {
            OGMASQUESetFailure(client, OGMASQUEFailureProtocol, "не хватает памяти для капсул HTTP/2");
            return 0;
        }
    }
    if (received != OGCoreStreamAgain) {
        OGMASQUESetFailure(client, OGMASQUEFailureNetwork, "сервер закрыл туннель");
        return 0;
    }
    if (!OGMASQUEDeliverCapsules(client) || !OGMASQUESendHTTP2(client)) return 0;
    pingAge = OGCoreH2PingAgeMillis(client->h2);
    if (pingAge > OGMASQUEPingTimeout) {
        OGMASQUESetFailure(client, OGMASQUEFailureNetwork, "сервер перестал отвечать на HTTP/2-пинг");
        return 0;
    }
    if (pingAge < 0 && OGCoreH2IdleMillis(client->h2) >= OGMASQUEPingInterval && !OGCoreH2SendPing(client->h2)) {
        OGMASQUESetFailure(client, OGMASQUEFailureNetwork, "не удалось отправить HTTP/2-пинг");
        return 0;
    }
    return 1;
}

static int OGMASQUEStepHTTP3(OGMASQUEClient *client)
{
    OGMASQUEPumpHTTP3(client, OGMASQUEPollInterval);
    if (OGQUICConnectionState(client->quic) != OGQUICStateEstablished) {
        const char *reason = OGQUICConnectionError(client->quic);
        OGMASQUESetFailure(client, OGMASQUEQUICRejected(client) ? OGMASQUEFailureRejected : OGMASQUEFailureNetwork,
                           "%s", reason ? reason : "QUIC-соединение закрыто");
        return 0;
    }
    if (!OGMASQUEServiceHTTP3(client)) return 0;
    OGMASQUEDeliverHTTP3(client);
    OGMASQUESendHTTP3(client);
    OGMASQUEFlushHTTP3(client);
    return 1;
}

static void *OGMASQUELoop(void *context)
{
    OGMASQUEClient *client = context;
    while (!client->closing) {
        int running = client->transport == OGMASQUETransportHTTP3 ? OGMASQUEStepHTTP3(client) : OGMASQUEStepHTTP2(client);
        if (!running) break;
    }
    pthread_mutex_lock(&client->lock);
    client->alive = 0;
    pthread_mutex_unlock(&client->lock);
    return NULL;
}

static void OGMASQUEDestroy(OGMASQUEClient *client)
{
    if (client->quic) {
        if (OGQUICConnectionState(client->quic) == OGQUICStateEstablished && client->socket >= 0) {
            OGQUICConnectionClose(client->quic, OGMASQUEErrorNone, "");
            OGMASQUEFlushHTTP3(client);
        }
        OGQUICConnectionDestroy(client->quic);
    }
    if (client->h2) {
        if (client->h2Stream > 0 && !OGCoreH2Failed(client->h2)) OGCoreH2Close(client->h2, client->h2Stream);
        OGCoreH2Destroy(client->h2);
    }
    if (client->tls) OGCoreTLSClose(client->tls);
    if (client->socket >= 0) close(client->socket);
    if (client->wake[0] >= 0) close(client->wake[0]);
    if (client->wake[1] >= 0) close(client->wake[1]);
    for (size_t i = 0; i < client->peerStreamCount; i++) OGQUICBufferFree(&client->peerStreams[i].buffer);
    OGQUICBufferFree(&client->response);
    OGQUICBufferFree(&client->capsules);
    OGMASQUEFreePackets(client->outgoing);
    pthread_mutex_destroy(&client->lock);
    free(client);
}

OGMASQUEClient *OGMASQUEClientCreate(const OGMASQUEOptions *options, OGMASQUEFailure *failure, char *error, size_t errorCapacity)
{
    OGMASQUEFailure result = OGMASQUEFailureProtocol;
    OGMASQUEClient *client;
    int connected = 0;
    if (failure) *failure = OGMASQUEFailureNone;
    if (!options || !options->host || !options->serverName || !options->authority || !options->handler ||
        !options->clientKey || !options->clientCertificateLength || !options->peerPublicKeyLength) {
        snprintf(error, errorCapacity, "не заданы параметры MASQUE");
        if (failure) *failure = OGMASQUEFailureProtocol;
        return NULL;
    }
    client = calloc(1, sizeof(*client));
    if (!client) {
        snprintf(error, errorCapacity, "не хватает памяти");
        if (failure) *failure = OGMASQUEFailureProtocol;
        return NULL;
    }
    client->transport = options->transport;
    client->handler = options->handler;
    client->context = options->context;
    client->socket = -1;
    client->wake[0] = -1;
    client->wake[1] = -1;
    client->requestStream = -1;
    client->h2Stream = -1;
    client->outgoingTail = &client->outgoing;
    if (pthread_mutex_init(&client->lock, NULL) != 0) {
        free(client);
        snprintf(error, errorCapacity, "не удалось создать блокировку");
        if (failure) *failure = OGMASQUEFailureProtocol;
        return NULL;
    }
    if (pipe(client->wake) == 0 && fcntl(client->wake[0], F_SETFL, O_NONBLOCK) == 0 && fcntl(client->wake[1], F_SETFL, O_NONBLOCK) == 0) {
        connected = client->transport == OGMASQUETransportHTTP3
            ? OGMASQUEConnectHTTP3(client, options, &result, error, errorCapacity)
            : OGMASQUEConnectHTTP2(client, options, &result, error, errorCapacity);
    } else {
        snprintf(error, errorCapacity, "не удалось создать канал пробуждения");
    }
    if (connected) {
        client->alive = 1;
        if (pthread_create(&client->thread, NULL, OGMASQUELoop, client) == 0) {
            client->threadStarted = 1;
        } else {
            connected = 0;
            client->alive = 0;
            result = OGMASQUEFailureProtocol;
            snprintf(error, errorCapacity, "не удалось запустить поток MASQUE");
        }
    }
    if (!connected) {
        OGMASQUEDestroy(client);
        if (failure) *failure = result;
        return NULL;
    }
    return client;
}

int OGMASQUEClientSend(OGMASQUEClient *client, const uint8_t *packet, size_t length)
{
    OGMASQUEPacket *item;
    int queued = 0;
    if (!client || !length || length > client->packetLimit || !client->alive) return 0;
    item = malloc(sizeof(*item) + length);
    if (!item) return 0;
    item->next = NULL;
    item->length = length;
    memcpy(item->bytes, packet, length);
    pthread_mutex_lock(&client->lock);
    if (client->alive && !client->closing && client->outgoingCount < OGMASQUEOutgoingLimit) {
        *client->outgoingTail = item;
        client->outgoingTail = &item->next;
        client->outgoingCount++;
        queued = 1;
    }
    pthread_mutex_unlock(&client->lock);
    if (!queued) {
        free(item);
        return 0;
    }
    OGMASQUEWake(client);
    return 1;
}

size_t OGMASQUEClientPacketLimit(OGMASQUEClient *client)
{
    return client ? client->packetLimit : 0;
}

int OGMASQUEClientAlive(OGMASQUEClient *client)
{
    int alive;
    if (!client) return 0;
    pthread_mutex_lock(&client->lock);
    alive = client->alive && !client->closing;
    pthread_mutex_unlock(&client->lock);
    return alive;
}

OGMASQUEFailure OGMASQUEClientFailure(OGMASQUEClient *client, char *error, size_t errorCapacity)
{
    OGMASQUEFailure failure;
    if (errorCapacity) error[0] = 0;
    if (!client) return OGMASQUEFailureNone;
    pthread_mutex_lock(&client->lock);
    failure = client->failure[0] ? client->failureKind : OGMASQUEFailureNone;
    if (errorCapacity) snprintf(error, errorCapacity, "%s", client->failure);
    pthread_mutex_unlock(&client->lock);
    return failure;
}

void OGMASQUEClientClose(OGMASQUEClient *client)
{
    if (!client) return;
    pthread_mutex_lock(&client->lock);
    client->closing = 1;
    pthread_mutex_unlock(&client->lock);
    OGMASQUEWake(client);
    if (client->threadStarted) pthread_join(client->thread, NULL);
    OGMASQUEDestroy(client);
}
