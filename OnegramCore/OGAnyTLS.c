#include "OGAnyTLS.h"
#include "OGCoreProxyCodec.h"
#include "OGCoreSocket.h"
#include "OGCoreStream.h"
#include "OGCoreSupport.h"

#include <dispatch/dispatch.h>
#include <errno.h>
#include <openssl/crypto.h>
#include <openssl/evp.h>
#include <poll.h>
#include <pthread.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

enum {
    OGAnyTLSCommandWaste = 0,
    OGAnyTLSCommandOpen = 1,
    OGAnyTLSCommandPush = 2,
    OGAnyTLSCommandFinish = 3,
    OGAnyTLSCommandSettings = 4,
    OGAnyTLSCommandAlert = 5,
    OGAnyTLSCommandScheme = 6,
    OGAnyTLSCommandOpened = 7,
    OGAnyTLSCommandHeartRequest = 8,
    OGAnyTLSCommandHeartResponse = 9,
    OGAnyTLSCommandServerSettings = 10
};

enum {
    OGAnyTLSHeaderLength = 7,
    OGAnyTLSChunkLimit = 16384 - 7,
    OGAnyTLSStepLimit = 512,
    OGAnyTLSPacketLimit = 256,
    OGAnyTLSSizeLimit = 65535 - 7,
    OGAnyTLSSchemeLimit = 16384,
    OGAnyTLSClientLimit = 32,
    OGAnyTLSIdleLimit = 60000,
    OGAnyTLSSweepInterval = 30000,
    OGAnyTLSOpenWait = 5000,
    OGAnyTLSQuietWait = 60000,
    OGAnyTLSHeartWait = 10000,
    OGAnyTLSDrainRounds = 16
};

const char OGDatagramStreamHost[] = "sp.v2.udp-over-tcp.arpa";

static const char OGAnyTLSDefaultScheme[] =
    "stop=8\n"
    "0=30-30\n"
    "1=100-400\n"
    "2=400-500,c,500-1000,c,500-1000,c,500-1000,c,500-1000\n"
    "3=9-9,500-1000\n"
    "4=500-1000\n"
    "5=500-1000\n"
    "6=500-1000\n"
    "7=500-1000";

typedef struct {
    uint32_t packet;
    uint32_t from;
    uint32_t to;
} OGAnyTLSStep;

typedef struct {
    int references;
    char digest[33];
    uint32_t stop;
    size_t count;
    OGAnyTLSStep steps[OGAnyTLSStepLimit];
} OGAnyTLSScheme;

struct OGAnyTLSClient {
    char *identity;
    uint8_t password[32];
    int references;
    uint64_t sequence;
    int64_t usedAt;
    OGAnyTLSScheme *scheme;
    OGAnyTLSStream *idle;
    OGAnyTLSClient *next;
};

struct OGAnyTLSStream {
    OGAnyTLSClient *client;
    OGAnyTLSScheme *scheme;
    OGAnyTLSStream *next;
    OGCoreTLS *tls;
    int fd;
    uint64_t sequence;
    unsigned long generation;
    int64_t idleSince;
    uint32_t packet;
    uint32_t lastStream;
    uint32_t streamID;
    int version;
    int pooled;
    int reused;
    int settled;
    int dead;
    int spoken;
    int opened;
    int acknowledged;
    int finished;
    OGAnyTLSFailure failure;
    char message[256];
    int64_t openedAt;
    int64_t receivedAt;
    int64_t heartAt;
    uint8_t header[OGAnyTLSHeaderLength];
    size_t headerLength;
    size_t remaining;
    OGProxyBuffer control;
    uint8_t input[16384];
    size_t inputStart;
    size_t inputEnd;
};

static pthread_mutex_t OGAnyTLSLock = PTHREAD_MUTEX_INITIALIZER;
static OGAnyTLSClient *OGAnyTLSClients;
static int OGAnyTLSSweepScheduled;

static int64_t OGAnyTLSNow(void)
{
    struct timeval now;
    gettimeofday(&now, NULL);
    return (int64_t)now.tv_sec * 1000 + now.tv_usec / 1000;
}

static uint32_t OGAnyTLSRead32(const uint8_t *bytes)
{
    return ((uint32_t)bytes[0] << 24) | ((uint32_t)bytes[1] << 16) | ((uint32_t)bytes[2] << 8) | bytes[3];
}

static int OGAnyTLSNumber(const char **cursor, const char *end, uint32_t *value)
{
    uint32_t number = 0;
    const char *start = *cursor;
    while (*cursor < end && **cursor >= '0' && **cursor <= '9') {
        number = number * 10 + (uint32_t)(**cursor - '0');
        if (number > 65535) return 0;
        (*cursor)++;
    }
    *value = number;
    return *cursor > start;
}

static int OGAnyTLSParseLine(OGAnyTLSScheme *scheme, const char *cursor, const char *end)
{
    uint32_t packet;
    if (end - cursor > 5 && memcmp(cursor, "stop=", 5) == 0) {
        cursor += 5;
        return OGAnyTLSNumber(&cursor, end, &scheme->stop) && cursor == end;
    }
    if (!OGAnyTLSNumber(&cursor, end, &packet) || cursor == end || *cursor++ != '=') return 0;
    while (cursor < end) {
        OGAnyTLSStep *step = &scheme->steps[scheme->count];
        if (scheme->count == OGAnyTLSStepLimit) return 0;
        memset(step, 0, sizeof(*step));
        step->packet = packet;
        if (*cursor == 'c') cursor++;
        else {
            if (!OGAnyTLSNumber(&cursor, end, &step->from) || cursor == end || *cursor++ != '-' || !OGAnyTLSNumber(&cursor, end, &step->to)) return 0;
            if (step->from > step->to) {
                uint32_t swap = step->from;
                step->from = step->to;
                step->to = swap;
            }
            if (!step->to || step->to > OGAnyTLSSizeLimit) return 0;
        }
        scheme->count++;
        if (cursor < end && *cursor++ != ',') return 0;
    }
    return 1;
}

static OGAnyTLSScheme *OGAnyTLSSchemeCreate(const char *text, size_t length)
{
    OGAnyTLSScheme *scheme = length && length <= OGAnyTLSSchemeLimit ? calloc(1, sizeof(*scheme)) : NULL;
    uint8_t digest[EVP_MAX_MD_SIZE];
    unsigned digestLength = 0;
    const char *cursor = text, *end = text + length;
    if (!scheme) return NULL;
    while (cursor < end) {
        const char *next = memchr(cursor, '\n', (size_t)(end - cursor));
        const char *stop = next ? next : end;
        const char *lineEnd = stop > cursor && stop[-1] == '\r' ? stop - 1 : stop;
        if (lineEnd > cursor && !OGAnyTLSParseLine(scheme, cursor, lineEnd)) goto failed;
        cursor = next ? next + 1 : end;
    }
    if (!scheme->stop || scheme->stop > OGAnyTLSPacketLimit ||
        EVP_Digest(text, length, digest, &digestLength, EVP_md5(), NULL) != 1 || digestLength != 16) goto failed;
    for (unsigned i = 0; i < digestLength; i++) snprintf(scheme->digest + i * 2, 3, "%02x", digest[i]);
    scheme->references = 1;
    return scheme;
failed:
    free(scheme);
    return NULL;
}

static void OGAnyTLSSchemeReleaseLocked(OGAnyTLSScheme *scheme)
{
    if (scheme && --scheme->references == 0) free(scheme);
}

static size_t OGAnyTLSStepSize(const OGAnyTLSStep *step)
{
    return step->from + OGCoreRandomUniform(step->to - step->from + 1);
}

static void OGAnyTLSClientFree(OGAnyTLSClient *client)
{
    if (client->scheme) OGAnyTLSSchemeReleaseLocked(client->scheme);
    OPENSSL_cleanse(client->password, sizeof(client->password));
    free(client->identity);
    free(client);
}

static void OGAnyTLSTrimClientsLocked(void)
{
    for (;;) {
        size_t count = 0;
        OGAnyTLSClient *oldest = NULL, **link = &OGAnyTLSClients;
        for (OGAnyTLSClient *client = OGAnyTLSClients; client; client = client->next) {
            count++;
            if (!client->references && !client->idle && (!oldest || client->usedAt < oldest->usedAt)) oldest = client;
        }
        if (count < OGAnyTLSClientLimit || !oldest) return;
        while (*link != oldest) link = &(*link)->next;
        *link = oldest->next;
        OGAnyTLSClientFree(oldest);
    }
}

OGAnyTLSClient *OGAnyTLSClientShared(const char *identity, const char *password)
{
    OGAnyTLSClient *client;
    unsigned length = 0;
    pthread_mutex_lock(&OGAnyTLSLock);
    for (client = OGAnyTLSClients; client; client = client->next) if (strcmp(client->identity, identity) == 0) break;
    if (!client && (client = calloc(1, sizeof(*client)))) {
        client->identity = strdup(identity);
        client->scheme = OGAnyTLSSchemeCreate(OGAnyTLSDefaultScheme, sizeof(OGAnyTLSDefaultScheme) - 1);
        if (!client->identity || !client->scheme || EVP_Digest(password, strlen(password), client->password, &length, EVP_sha256(), NULL) != 1) {
            OGAnyTLSClientFree(client);
            client = NULL;
        } else {
            OGAnyTLSTrimClientsLocked();
            client->next = OGAnyTLSClients;
            OGAnyTLSClients = client;
        }
    }
    if (client) {
        client->references++;
        client->usedAt = OGAnyTLSNow();
    }
    pthread_mutex_unlock(&OGAnyTLSLock);
    return client;
}

void OGAnyTLSClientRelease(OGAnyTLSClient *client)
{
    if (!client) return;
    pthread_mutex_lock(&OGAnyTLSLock);
    client->references--;
    client->usedAt = OGAnyTLSNow();
    pthread_mutex_unlock(&OGAnyTLSLock);
}

static void OGAnyTLSDestroy(OGAnyTLSStream *stream)
{
    OGCoreTLSClose(stream->tls);
    close(stream->fd);
    pthread_mutex_lock(&OGAnyTLSLock);
    stream->client->references--;
    OGAnyTLSSchemeReleaseLocked(stream->scheme);
    pthread_mutex_unlock(&OGAnyTLSLock);
    OGProxyBufferFree(&stream->control);
    OPENSSL_cleanse(stream, sizeof(*stream));
    free(stream);
}

static void OGAnyTLSDestroyList(OGAnyTLSStream *stream)
{
    while (stream) {
        OGAnyTLSStream *next = stream->next;
        OGAnyTLSDestroy(stream);
        stream = next;
    }
}

static int OGAnyTLSFail(OGAnyTLSStream *stream, OGAnyTLSFailure failure)
{
    if (stream->failure == OGAnyTLSFailureNone) stream->failure = failure;
    stream->dead = 1;
    return 0;
}

static int OGAnyTLSSend(OGAnyTLSStream *stream, const uint8_t *bytes, size_t length)
{
    return OGCoreTLSWrite(stream->tls, bytes, length) ? 1 : OGAnyTLSFail(stream, OGAnyTLSFailureClosed);
}

static int OGAnyTLSAppendFrame(OGProxyBuffer *buffer, uint8_t command, uint32_t streamID, const uint8_t *bytes, size_t length)
{
    uint8_t header[OGAnyTLSHeaderLength] = {command, (uint8_t)(streamID >> 24), (uint8_t)(streamID >> 16), (uint8_t)(streamID >> 8), (uint8_t)streamID,
        (uint8_t)(length >> 8), (uint8_t)length};
    return length <= 65535 && OGProxyBufferAppend(buffer, header, sizeof(header)) && (!length || OGProxyBufferAppend(buffer, bytes, length));
}

static int OGAnyTLSAppendWaste(OGProxyBuffer *buffer, size_t length)
{
    uint8_t *zeros = calloc(1, length + 1);
    int appended = zeros && OGAnyTLSAppendFrame(buffer, OGAnyTLSCommandWaste, 0, zeros, length);
    free(zeros);
    return appended;
}

static int OGAnyTLSSendPacket(OGAnyTLSStream *stream, const uint8_t *bytes, size_t length)
{
    const OGAnyTLSScheme *scheme = stream->scheme;
    uint32_t packet = stream->packet;
    size_t offset = 0;
    if (packet >= scheme->stop) return OGAnyTLSSend(stream, bytes, length);
    stream->packet++;
    for (size_t i = 0; i < scheme->count; i++) {
        const OGAnyTLSStep *step = &scheme->steps[i];
        OGProxyBuffer padded = {0};
        size_t left = length - offset, size;
        int sent;
        if (step->packet != packet) continue;
        if (!step->to) {
            if (!left) return 1;
            continue;
        }
        size = OGAnyTLSStepSize(step);
        if (!size) continue;
        if (left >= size || (left && size - left < OGAnyTLSHeaderLength)) {
            size_t chunk = left < size ? left : size;
            if (!OGAnyTLSSend(stream, bytes + offset, chunk)) return 0;
            offset += chunk;
            continue;
        }
        size -= left;
        sent = (!left || OGProxyBufferAppend(&padded, bytes + offset, left)) &&
            OGAnyTLSAppendWaste(&padded, size > OGAnyTLSHeaderLength ? size - OGAnyTLSHeaderLength : 0);
        sent = sent ? OGAnyTLSSend(stream, padded.data, padded.length) : OGAnyTLSFail(stream, OGAnyTLSFailureMemory);
        OGProxyBufferFree(&padded);
        if (!sent) return 0;
        offset = length;
    }
    return offset == length || OGAnyTLSSend(stream, bytes + offset, length - offset);
}

static int OGAnyTLSAuthenticate(OGAnyTLSStream *stream)
{
    uint8_t *request;
    size_t padding = 0;
    int sent;
    for (size_t i = 0; i < stream->scheme->count; i++) {
        if (stream->scheme->steps[i].packet != 0 || !stream->scheme->steps[i].to) continue;
        padding = OGAnyTLSStepSize(&stream->scheme->steps[i]);
        break;
    }
    request = calloc(1, 34 + padding);
    if (!request) return 0;
    memcpy(request, stream->client->password, 32);
    request[32] = (uint8_t)(padding >> 8);
    request[33] = (uint8_t)padding;
    sent = OGAnyTLSSend(stream, request, 34 + padding);
    OPENSSL_cleanse(request, 34);
    free(request);
    stream->packet = 1;
    return sent;
}

OGAnyTLSStream *OGAnyTLSClientAttach(OGAnyTLSClient *client, int fd, OGCoreTLS *tls, int pooled)
{
    OGAnyTLSStream *stream = calloc(1, sizeof(*stream));
    if (!stream) return NULL;
    stream->client = client;
    stream->tls = tls;
    stream->fd = fd;
    stream->pooled = pooled;
    stream->version = 1;
    stream->generation = OGCoreSocketNetworkGeneration();
    stream->receivedAt = OGAnyTLSNow();
    pthread_mutex_lock(&OGAnyTLSLock);
    client->references++;
    stream->sequence = ++client->sequence;
    stream->scheme = client->scheme;
    stream->scheme->references++;
    pthread_mutex_unlock(&OGAnyTLSLock);
    if (OGAnyTLSAuthenticate(stream)) return stream;
    pthread_mutex_lock(&OGAnyTLSLock);
    client->references--;
    OGAnyTLSSchemeReleaseLocked(stream->scheme);
    pthread_mutex_unlock(&OGAnyTLSLock);
    free(stream);
    return NULL;
}

static int OGAnyTLSReadable(const OGAnyTLSStream *stream)
{
    struct pollfd item = {stream->fd, POLLIN, 0};
    int ready;
    do {
        ready = poll(&item, 1, 0);
    } while (ready < 0 && errno == EINTR);
    return ready != 0;
}

static int OGAnyTLSWritable(const OGAnyTLSStream *stream)
{
    struct pollfd item = {stream->fd, POLLOUT, 0};
    int ready;
    do {
        ready = poll(&item, 1, 0);
    } while (ready < 0 && errno == EINTR);
    return ready > 0 && (item.revents & POLLOUT) && !(item.revents & (POLLHUP | POLLERR | POLLNVAL));
}

static int OGAnyTLSHealthy(OGAnyTLSStream *stream)
{
    uint8_t unused;
    int64_t now = OGAnyTLSNow();
    if (stream->dead || stream->generation != OGCoreSocketNetworkGeneration() ||
        now < stream->idleSince || now - stream->idleSince > OGAnyTLSIdleLimit) return 0;
    for (int i = 0; i < OGAnyTLSDrainRounds && (stream->inputEnd > stream->inputStart || OGAnyTLSReadable(stream)); i++)
        if (OGAnyTLSRead(stream, &unused, 1) != OGCoreStreamAgain) return 0;
    return !stream->dead && OGAnyTLSWritable(stream);
}

OGAnyTLSStream *OGAnyTLSClientReuse(OGAnyTLSClient *client)
{
    for (;;) {
        OGAnyTLSStream **chosen = NULL, *stream;
        pthread_mutex_lock(&OGAnyTLSLock);
        for (OGAnyTLSStream **link = &client->idle; *link; link = &(*link)->next)
            if (!chosen || (*link)->sequence > (*chosen)->sequence) chosen = link;
        stream = chosen ? *chosen : NULL;
        if (stream) *chosen = stream->next;
        pthread_mutex_unlock(&OGAnyTLSLock);
        if (!stream) return NULL;
        stream->next = NULL;
        if (OGAnyTLSHealthy(stream)) {
            stream->reused = 1;
            return stream;
        }
        OGAnyTLSDestroy(stream);
    }
}

static void OGAnyTLSScheduleSweepLocked(void);

static void OGAnyTLSReturn(OGAnyTLSStream *stream, int renew)
{
    pthread_mutex_lock(&OGAnyTLSLock);
    if (renew) stream->idleSince = OGAnyTLSNow();
    stream->next = stream->client->idle;
    stream->client->idle = stream;
    OGAnyTLSScheduleSweepLocked();
    pthread_mutex_unlock(&OGAnyTLSLock);
}

static void OGAnyTLSSweep(void *context)
{
    OGAnyTLSStream *waiting = NULL;
    (void)context;
    pthread_mutex_lock(&OGAnyTLSLock);
    OGAnyTLSSweepScheduled = 0;
    for (OGAnyTLSClient *client = OGAnyTLSClients; client; client = client->next) {
        while (client->idle) {
            OGAnyTLSStream *stream = client->idle;
            client->idle = stream->next;
            stream->next = waiting;
            waiting = stream;
        }
    }
    pthread_mutex_unlock(&OGAnyTLSLock);
    while (waiting) {
        OGAnyTLSStream *stream = waiting;
        waiting = stream->next;
        stream->next = NULL;
        if (OGAnyTLSHealthy(stream)) OGAnyTLSReturn(stream, 0);
        else OGAnyTLSDestroy(stream);
    }
}

static void OGAnyTLSScheduleSweepLocked(void)
{
    if (OGAnyTLSSweepScheduled) return;
    OGAnyTLSSweepScheduled = 1;
    dispatch_after_f(dispatch_time(DISPATCH_TIME_NOW, (int64_t)OGAnyTLSSweepInterval * (int64_t)NSEC_PER_MSEC),
                     dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), NULL, OGAnyTLSSweep);
}

int OGAnyTLSDescriptor(const OGAnyTLSStream *stream)
{
    return stream->fd;
}

size_t OGDatagramStreamRequest(uint8_t *out, size_t capacity, const char *host, uint16_t port)
{
    size_t length;
    if (capacity < 2) return 0;
    out[0] = 1;
    length = OGProxyWriteAddress(out + 1, capacity - 1, host, port, 0, 1, 3, 4);
    return length ? length + 1 : 0;
}

int OGAnyTLSOpen(OGAnyTLSStream *stream, int datagram, const char *host, uint16_t port, const uint8_t *payload, size_t length)
{
    OGProxyBuffer opening = {0}, content = {0};
    uint8_t address[OGDatagramStreamRequestLimit], request[OGDatagramStreamRequestLimit];
    size_t addressLength = OGProxyWriteAddress(address, sizeof(address), datagram ? OGDatagramStreamHost : host,
                                               datagram ? OGDatagramStreamPort : port, 0, 1, 3, 4);
    size_t requestLength = datagram ? OGDatagramStreamRequest(request, sizeof(request), host, port) : 0;
    int ready, sent;
    if (!addressLength || (datagram && !requestLength) || stream->dead || stream->lastStream == UINT32_MAX) return 0;
    stream->streamID = ++stream->lastStream;
    ready = 1;
    if (!stream->settled) {
        char settings[128];
        int size = snprintf(settings, sizeof(settings), "v=2\nclient=Core\npadding-md5=%s", stream->scheme->digest);
        ready = size > 0 && (size_t)size < sizeof(settings) &&
            OGAnyTLSAppendFrame(&opening, OGAnyTLSCommandSettings, 0, (const uint8_t *)settings, (size_t)size);
    }
    ready = ready && OGAnyTLSAppendFrame(&opening, OGAnyTLSCommandOpen, stream->streamID, NULL, 0) &&
        OGAnyTLSAppendFrame(&opening, OGAnyTLSCommandPush, stream->streamID, address, addressLength);
    if (ready && requestLength) {
        ready = OGProxyBufferAppend(&content, request, requestLength) && (!length || OGProxyBufferAppend(&content, payload, length));
        payload = content.data;
        length = content.length;
    }
    if (ready && length && stream->packet >= stream->scheme->stop && opening.length + OGAnyTLSHeaderLength + length <= OGAnyTLSChunkLimit) {
        ready = OGAnyTLSAppendFrame(&opening, OGAnyTLSCommandPush, stream->streamID, payload, length);
        length = 0;
    }
    if (ready) {
        stream->settled = 1;
        stream->opened = 1;
        stream->openedAt = OGAnyTLSNow();
        sent = OGAnyTLSSendPacket(stream, opening.data, opening.length) && OGAnyTLSWrite(stream, payload, length);
    } else sent = OGAnyTLSFail(stream, OGAnyTLSFailureMemory);
    OGProxyBufferFree(&opening);
    OGProxyBufferFree(&content);
    return sent;
}

int OGAnyTLSWrite(OGAnyTLSStream *stream, const uint8_t *bytes, size_t length)
{
    OGProxyBuffer frame = {0};
    int sent = 1;
    if (stream->dead || stream->finished) return !length && !stream->dead;
    while (sent && length) {
        size_t chunk = length < OGAnyTLSChunkLimit ? length : (size_t)OGAnyTLSChunkLimit;
        frame.length = 0;
        sent = OGAnyTLSAppendFrame(&frame, OGAnyTLSCommandPush, stream->streamID, bytes, chunk) ?
            OGAnyTLSSendPacket(stream, frame.data, frame.length) : OGAnyTLSFail(stream, OGAnyTLSFailureMemory);
        bytes += chunk;
        length -= chunk;
    }
    OGProxyBufferFree(&frame);
    return sent;
}

static void OGAnyTLSTakeMessage(OGAnyTLSStream *stream)
{
    size_t length = stream->control.length < sizeof(stream->message) - 1 ? stream->control.length : sizeof(stream->message) - 1;
    for (size_t i = 0; i < length; i++) {
        uint8_t byte = stream->control.data[i];
        stream->message[i] = byte < 32 || byte == 127 ? ' ' : (char)byte;
    }
    stream->message[length] = 0;
}

static void OGAnyTLSAcceptScheme(OGAnyTLSStream *stream)
{
    OGAnyTLSScheme *scheme = OGAnyTLSSchemeCreate((const char *)stream->control.data, stream->control.length);
    if (!scheme) return;
    pthread_mutex_lock(&OGAnyTLSLock);
    OGAnyTLSSchemeReleaseLocked(stream->client->scheme);
    stream->client->scheme = scheme;
    pthread_mutex_unlock(&OGAnyTLSLock);
}

static void OGAnyTLSAcceptSettings(OGAnyTLSStream *stream)
{
    const char *cursor = (const char *)stream->control.data, *end = cursor + stream->control.length;
    while (cursor < end) {
        const char *next = memchr(cursor, '\n', (size_t)(end - cursor));
        const char *stop = next ? next : end;
        uint32_t version;
        if (stop - cursor > 2 && cursor[0] == 'v' && cursor[1] == '=') {
            cursor += 2;
            if (OGAnyTLSNumber(&cursor, stop, &version) && version) stream->version = (int)version;
        }
        cursor = next ? next + 1 : end;
    }
}

static int OGAnyTLSCollects(uint8_t command)
{
    return command == OGAnyTLSCommandAlert || command == OGAnyTLSCommandScheme || command == OGAnyTLSCommandOpened ||
        command == OGAnyTLSCommandServerSettings;
}

static int OGAnyTLSFinishFrame(OGAnyTLSStream *stream)
{
    uint8_t command = stream->header[0];
    int current = stream->opened && OGAnyTLSRead32(stream->header + 1) == stream->streamID;
    int accepted = 1;
    if (command == OGAnyTLSCommandFinish && current) {
        stream->finished = 1;
    } else if (command == OGAnyTLSCommandOpened && current) {
        if (stream->control.length) {
            OGAnyTLSTakeMessage(stream);
            if (stream->failure == OGAnyTLSFailureNone) stream->failure = OGAnyTLSFailureRefused;
        } else stream->acknowledged = 1;
    } else if (command == OGAnyTLSCommandAlert) {
        OGAnyTLSTakeMessage(stream);
        accepted = OGAnyTLSFail(stream, OGAnyTLSFailureAlert);
    } else if (command == OGAnyTLSCommandScheme) {
        if (stream->control.length) OGAnyTLSAcceptScheme(stream);
    } else if (command == OGAnyTLSCommandServerSettings) {
        if (stream->control.length) OGAnyTLSAcceptSettings(stream);
    } else if (command == OGAnyTLSCommandHeartRequest) {
        uint8_t answer[OGAnyTLSHeaderLength] = {OGAnyTLSCommandHeartResponse, stream->header[1], stream->header[2], stream->header[3], stream->header[4], 0, 0};
        accepted = OGAnyTLSSendPacket(stream, answer, sizeof(answer));
    }
    OGProxyBufferFree(&stream->control);
    stream->headerLength = 0;
    return accepted;
}

static int OGAnyTLSBeginFrame(OGAnyTLSStream *stream)
{
    uint8_t command = stream->header[0];
    if (!stream->spoken && command > OGAnyTLSCommandServerSettings) return OGAnyTLSFail(stream, OGAnyTLSFailureProtocol);
    stream->spoken = 1;
    stream->remaining = ((size_t)stream->header[5] << 8) | stream->header[6];
    return stream->remaining || OGAnyTLSFinishFrame(stream);
}

static ssize_t OGAnyTLSParse(OGAnyTLSStream *stream, uint8_t *bytes, size_t capacity)
{
    while (stream->inputStart < stream->inputEnd && !stream->finished && stream->failure == OGAnyTLSFailureNone) {
        size_t available = stream->inputEnd - stream->inputStart, count;
        const uint8_t *input = stream->input + stream->inputStart;
        uint8_t command;
        if (stream->headerLength < OGAnyTLSHeaderLength) {
            count = OGAnyTLSHeaderLength - stream->headerLength;
            if (count > available) count = available;
            memcpy(stream->header + stream->headerLength, input, count);
            stream->headerLength += count;
            stream->inputStart += count;
            if (stream->headerLength == OGAnyTLSHeaderLength && !OGAnyTLSBeginFrame(stream)) return -1;
            continue;
        }
        command = stream->header[0];
        count = stream->remaining < available ? stream->remaining : available;
        if (command == OGAnyTLSCommandPush && stream->opened && OGAnyTLSRead32(stream->header + 1) == stream->streamID) {
            if (count > capacity) count = capacity;
            memcpy(bytes, input, count);
            stream->inputStart += count;
            stream->remaining -= count;
            stream->acknowledged = 1;
            if (!stream->remaining) stream->headerLength = 0;
            return (ssize_t)count;
        }
        if (OGAnyTLSCollects(command) && !OGProxyBufferAppend(&stream->control, input, count)) {
            OGAnyTLSFail(stream, OGAnyTLSFailureMemory);
            return -1;
        }
        stream->inputStart += count;
        stream->remaining -= count;
        if (!stream->remaining && !OGAnyTLSFinishFrame(stream)) return -1;
    }
    return OGCoreStreamAgain;
}

ssize_t OGAnyTLSRead(OGAnyTLSStream *stream, uint8_t *bytes, size_t capacity)
{
    int filled = stream->inputEnd > stream->inputStart;
    if (!capacity) return OGCoreStreamAgain;
    for (;;) {
        ssize_t count;
        if (stream->failure != OGAnyTLSFailureNone) return -1;
        if (stream->finished) return 0;
        count = OGAnyTLSParse(stream, bytes, capacity);
        if (count != OGCoreStreamAgain) return count;
        if (stream->failure != OGAnyTLSFailureNone || stream->finished) continue;
        if (filled) return OGCoreStreamAgain;
        stream->inputStart = stream->inputEnd = 0;
        count = OGCoreTLSRead(stream->tls, stream->input, sizeof(stream->input));
        if (count == OGCoreStreamAgain) return OGCoreStreamAgain;
        if (count <= 0) {
            int silent = count < 0 && (errno == EAGAIN || errno == EWOULDBLOCK);
            stream->dead = 1;
            if (count == 0 && stream->acknowledged) return 0;
            OGAnyTLSFail(stream, silent ? OGAnyTLSFailureSilent : OGAnyTLSFailureClosed);
            return -1;
        }
        stream->inputEnd = (size_t)count;
        stream->receivedAt = OGAnyTLSNow();
        stream->heartAt = 0;
        filled = 1;
    }
}

int OGAnyTLSPending(const OGAnyTLSStream *stream)
{
    return stream->inputEnd > stream->inputStart || stream->finished || stream->failure != OGAnyTLSFailureNone || OGCoreTLSPending(stream->tls);
}

int OGAnyTLSTimerMillis(const OGAnyTLSStream *stream)
{
    int64_t now = OGAnyTLSNow(), deadline;
    if (stream->version < 2 || !stream->opened || stream->finished) return -1;
    if (stream->heartAt) deadline = stream->heartAt + OGAnyTLSHeartWait;
    else if (stream->acknowledged) deadline = stream->receivedAt + OGAnyTLSQuietWait;
    else deadline = (stream->receivedAt > stream->openedAt ? stream->receivedAt : stream->openedAt) + OGAnyTLSOpenWait;
    if (deadline <= now) return 0;
    return deadline - now > OGAnyTLSQuietWait ? OGAnyTLSQuietWait : (int)(deadline - now);
}

int OGAnyTLSTick(OGAnyTLSStream *stream)
{
    uint8_t request[OGAnyTLSHeaderLength] = {OGAnyTLSCommandHeartRequest, 0, 0, 0, 0, 0, 0};
    if (OGAnyTLSTimerMillis(stream) != 0) return 1;
    if (!stream->heartAt) {
        stream->heartAt = OGAnyTLSNow();
        return OGAnyTLSSendPacket(stream, request, sizeof(request));
    }
    if (OGAnyTLSReadable(stream)) {
        stream->heartAt = OGAnyTLSNow();
        return 1;
    }
    return OGAnyTLSFail(stream, OGAnyTLSFailureSilent);
}

int OGAnyTLSStale(const OGAnyTLSStream *stream)
{
    return stream->reused && stream->dead && !stream->acknowledged &&
        (stream->failure == OGAnyTLSFailureClosed || stream->failure == OGAnyTLSFailureSilent);
}

OGAnyTLSFailure OGAnyTLSStreamFailure(const OGAnyTLSStream *stream)
{
    return stream->failure;
}

const char *OGAnyTLSMessage(const OGAnyTLSStream *stream)
{
    return stream->message;
}

static void OGAnyTLSDiscardIdle(OGAnyTLSClient *client)
{
    OGAnyTLSStream *idle;
    pthread_mutex_lock(&OGAnyTLSLock);
    idle = client->idle;
    client->idle = NULL;
    pthread_mutex_unlock(&OGAnyTLSLock);
    OGAnyTLSDestroyList(idle);
}

void OGAnyTLSClose(OGAnyTLSStream *stream)
{
    if (!stream) return;
    if (OGAnyTLSStale(stream)) OGAnyTLSDiscardIdle(stream->client);
    if (!stream->dead && stream->pooled && stream->opened && !stream->finished) {
        OGProxyBuffer frame = {0};
        if (!OGAnyTLSWritable(stream) || !OGAnyTLSAppendFrame(&frame, OGAnyTLSCommandFinish, stream->streamID, NULL, 0) ||
            !OGAnyTLSSendPacket(stream, frame.data, frame.length)) stream->dead = 1;
        OGProxyBufferFree(&frame);
    }
    if (stream->dead || !stream->pooled) {
        OGAnyTLSDestroy(stream);
        return;
    }
    stream->streamID = 0;
    stream->reused = 0;
    stream->opened = 0;
    stream->acknowledged = 0;
    stream->finished = 0;
    stream->failure = OGAnyTLSFailureNone;
    stream->message[0] = 0;
    stream->heartAt = 0;
    OGAnyTLSReturn(stream, 1);
}
