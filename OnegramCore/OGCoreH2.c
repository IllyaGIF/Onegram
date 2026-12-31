#include "OGCoreH2.h"
#include "OGCoreHPACK.h"

#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <unistd.h>
#if defined(__APPLE__)
#include <sys/sysctl.h>
#endif

enum {
    OGCoreH2FrameData = 0x0,
    OGCoreH2FrameHeaders = 0x1,
    OGCoreH2FramePriority = 0x2,
    OGCoreH2FrameReset = 0x3,
    OGCoreH2FrameSettings = 0x4,
    OGCoreH2FramePushPromise = 0x5,
    OGCoreH2FramePing = 0x6,
    OGCoreH2FrameGoAway = 0x7,
    OGCoreH2FrameWindowUpdate = 0x8,
    OGCoreH2FrameContinuation = 0x9
};

enum {
    OGCoreH2FlagEndStream = 0x1,
    OGCoreH2FlagAck = 0x1,
    OGCoreH2FlagEndHeaders = 0x4,
    OGCoreH2FlagPadded = 0x8,
    OGCoreH2FlagPriority = 0x20
};

enum {
    OGCoreH2DefaultFrameSize = 16384,
    OGCoreH2MaximumFrameSize = 16777215,
    OGCoreH2LocalStreamWindow = 4194304,
    OGCoreH2LocalConnectionWindow = 16777216,
    OGCoreH2SmallestConnectionWindow = 2097152,
    OGCoreH2MemoryShare = 64,
    OGCoreH2DefaultWindow = 65535,
    OGCoreH2StreamUpdateThreshold = 1048576,
    OGCoreH2ConnectionUpdateThreshold = 4194304,
    OGCoreH2HeaderBlockLimit = 262144,
    OGCoreH2ReadChunk = 16384
};

typedef struct {
    int32_t id;
    int64_t sendWindow;
    uint8_t *buffer;
    size_t start;
    size_t end;
    size_t capacity;
    size_t unacknowledged;
    int status;
    int grpcStatus;
    int localClosed;
    int remoteClosed;
    int reset;
    int discard;
} OGCoreH2Stream;

struct OGCoreH2Connection {
    OGCoreStream stream;
    int ownsStream;
    OGCoreHPACKDecoder *decoder;
    OGCoreH2Stream **streams;
    size_t streamCount;
    size_t streamCapacity;
    int32_t nextStreamID;
    int64_t sendWindow;
    int64_t peerInitialWindow;
    uint32_t peerMaxFrameSize;
    uint32_t peerMaxConcurrentStreams;
    size_t connectionUnacknowledged;
    uint8_t *input;
    size_t inputStart;
    size_t inputEnd;
    size_t inputCapacity;
    uint8_t *headerBlock;
    size_t headerBlockLength;
    int32_t headerStreamID;
    int headerEndStream;
    int failed;
    int goAway;
    int32_t lastStreamID;
    uint32_t localStreamWindow;
    uint32_t localConnectionWindow;
    uint64_t lastReceived;
    uint64_t pingSentAt;
    uint8_t pingPayload[8];
    int pingOutstanding;
    OGCoreH2Observer observer;
    void *observerContext;
};

static uint64_t OGCoreH2Now(void)
{
    struct timeval now;
    gettimeofday(&now, NULL);
    return (uint64_t)now.tv_sec * 1000 + (uint64_t)now.tv_usec / 1000;
}

static void OGCoreH2PutFrameHeader(uint8_t *out, size_t length, uint8_t type, uint8_t flags, int32_t streamID)
{
    out[0] = (uint8_t)(length >> 16);
    out[1] = (uint8_t)(length >> 8);
    out[2] = (uint8_t)length;
    out[3] = type;
    out[4] = flags;
    out[5] = (uint8_t)((uint32_t)streamID >> 24) & 0x7f;
    out[6] = (uint8_t)((uint32_t)streamID >> 16);
    out[7] = (uint8_t)((uint32_t)streamID >> 8);
    out[8] = (uint8_t)streamID;
}

static uint32_t OGCoreH2Read32(const uint8_t *bytes)
{
    return ((uint32_t)bytes[0] << 24) | ((uint32_t)bytes[1] << 16) | ((uint32_t)bytes[2] << 8) | bytes[3];
}

static int OGCoreH2Write(OGCoreH2Connection *connection, const uint8_t *bytes, size_t length)
{
    if (connection->failed) return 0;
    if (!connection->stream.write(connection->stream.context, bytes, length)) {
        connection->failed = 1;
        return 0;
    }
    return 1;
}

static int OGCoreH2WriteFrame(OGCoreH2Connection *connection, uint8_t type, uint8_t flags, int32_t streamID, const uint8_t *payload, size_t length)
{
    uint8_t stackFrame[9 + 64];
    uint8_t *frame = length <= 64 ? stackFrame : malloc(9 + length);
    int written;
    if (!frame) return 0;
    OGCoreH2PutFrameHeader(frame, length, type, flags, streamID);
    if (length) memcpy(frame + 9, payload, length);
    written = OGCoreH2Write(connection, frame, 9 + length);
    if (frame != stackFrame) free(frame);
    return written;
}

static int OGCoreH2WriteWindowUpdate(OGCoreH2Connection *connection, int32_t streamID, uint32_t increment)
{
    uint8_t payload[4] = {(uint8_t)((increment >> 24) & 0x7f), (uint8_t)(increment >> 16), (uint8_t)(increment >> 8), (uint8_t)increment};
    return OGCoreH2WriteFrame(connection, OGCoreH2FrameWindowUpdate, 0, streamID, payload, 4);
}

OGCoreH2Connection *OGCoreH2Create(const OGCoreStream *stream, int ownsStream)
{
    return OGCoreH2CreateWithWindow(stream, ownsStream, 0);
}

static uint64_t OGCoreH2PhysicalMemory(void)
{
#if defined(__APPLE__)
    uint64_t memory = 0;
    size_t length = sizeof(memory);
    return sysctlbyname("hw.memsize", &memory, &length, NULL, 0) == 0 && length == sizeof(memory) ? memory : 0;
#else
    long pages = sysconf(_SC_PHYS_PAGES), size = sysconf(_SC_PAGESIZE);
    return pages > 0 && size > 0 ? (uint64_t)pages * (uint64_t)size : 0;
#endif
}

static uint32_t OGCoreH2MemoryWindow;
static pthread_once_t OGCoreH2MemoryWindowOnce = PTHREAD_ONCE_INIT;

static void OGCoreH2MeasureMemory(void)
{
    uint64_t share = OGCoreH2PhysicalMemory() / OGCoreH2MemoryShare;
    OGCoreH2MemoryWindow = !share || share > OGCoreH2LocalConnectionWindow ? OGCoreH2LocalConnectionWindow
                         : share < OGCoreH2SmallestConnectionWindow ? OGCoreH2SmallestConnectionWindow : (uint32_t)share;
}

OGCoreH2Connection *OGCoreH2CreateWithWindow(const OGCoreStream *stream, int ownsStream, uint32_t streamWindow)
{
    static const uint8_t preface[] = "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n";
    uint8_t settings[12] = {0, 2, 0, 0, 0, 0, 0, 4, 0, 0, 0, 0};
    OGCoreH2Connection *connection = calloc(1, sizeof(*connection));
    if (!connection) return NULL;
    pthread_once(&OGCoreH2MemoryWindowOnce, OGCoreH2MeasureMemory);
    connection->localConnectionWindow = OGCoreH2MemoryWindow;
    connection->localStreamWindow = streamWindow >= OGCoreH2DefaultWindow && streamWindow <= 0x7fffffff ? streamWindow
                                  : OGCoreH2LocalStreamWindow < OGCoreH2MemoryWindow / 4 ? OGCoreH2LocalStreamWindow : OGCoreH2MemoryWindow / 4;
    if (connection->localStreamWindow > connection->localConnectionWindow) connection->localStreamWindow = connection->localConnectionWindow;
    connection->lastReceived = OGCoreH2Now();
    connection->stream = *stream;
    connection->ownsStream = ownsStream;
    connection->decoder = OGCoreHPACKDecoderCreate(4096);
    connection->inputCapacity = OGCoreH2DefaultFrameSize + 9 + OGCoreH2ReadChunk;
    connection->input = malloc(connection->inputCapacity);
    connection->nextStreamID = 1;
    connection->sendWindow = OGCoreH2DefaultWindow;
    connection->peerInitialWindow = OGCoreH2DefaultWindow;
    connection->peerMaxFrameSize = OGCoreH2DefaultFrameSize;
    connection->peerMaxConcurrentStreams = 100;
    settings[8] = (uint8_t)(connection->localStreamWindow >> 24);
    settings[9] = (uint8_t)(connection->localStreamWindow >> 16);
    settings[10] = (uint8_t)(connection->localStreamWindow >> 8);
    settings[11] = (uint8_t)connection->localStreamWindow;
    if (!connection->decoder || !connection->input ||
        !OGCoreH2Write(connection, preface, sizeof(preface) - 1) ||
        !OGCoreH2WriteFrame(connection, OGCoreH2FrameSettings, 0, 0, settings, sizeof(settings)) ||
        !OGCoreH2WriteWindowUpdate(connection, 0, connection->localConnectionWindow - OGCoreH2DefaultWindow)) {
        connection->ownsStream = 0;
        OGCoreH2Destroy(connection);
        return NULL;
    }
    return connection;
}

static void OGCoreH2FreeStream(OGCoreH2Stream *stream)
{
    if (!stream) return;
    free(stream->buffer);
    free(stream);
}

void OGCoreH2Destroy(OGCoreH2Connection *connection)
{
    if (!connection) return;
    for (size_t i = 0; i < connection->streamCount; i++) OGCoreH2FreeStream(connection->streams[i]);
    free(connection->streams);
    free(connection->input);
    free(connection->headerBlock);
    OGCoreHPACKDecoderDestroy(connection->decoder);
    if (connection->ownsStream && connection->stream.close) connection->stream.close(connection->stream.context);
    free(connection);
}

static OGCoreH2Stream *OGCoreH2Find(OGCoreH2Connection *connection, int32_t streamID)
{
    for (size_t i = 0; i < connection->streamCount; i++) {
        if (connection->streams[i]->id == streamID) return connection->streams[i];
    }
    return NULL;
}

static void OGCoreH2Remove(OGCoreH2Connection *connection, OGCoreH2Stream *stream)
{
    for (size_t i = 0; i < connection->streamCount; i++) {
        if (connection->streams[i] != stream) continue;
        memmove(connection->streams + i, connection->streams + i + 1, (connection->streamCount - i - 1) * sizeof(*connection->streams));
        connection->streamCount--;
        break;
    }
    OGCoreH2FreeStream(stream);
}

static size_t OGCoreH2ActiveStreams(OGCoreH2Connection *connection)
{
    size_t active = 0;
    for (size_t i = 0; i < connection->streamCount; i++) {
        OGCoreH2Stream *stream = connection->streams[i];
        if (!stream->reset && !(stream->localClosed && stream->remoteClosed)) active++;
    }
    return active;
}

static int OGCoreH2Acknowledge(OGCoreH2Connection *connection, OGCoreH2Stream *stream, size_t length)
{
    connection->connectionUnacknowledged += length;
    if (connection->connectionUnacknowledged >= (connection->localConnectionWindow / 4 < OGCoreH2ConnectionUpdateThreshold ? connection->localConnectionWindow / 4 : OGCoreH2ConnectionUpdateThreshold)) {
        if (!OGCoreH2WriteWindowUpdate(connection, 0, (uint32_t)connection->connectionUnacknowledged)) return 0;
        connection->connectionUnacknowledged = 0;
    }
    if (!stream || stream->remoteClosed || stream->reset) return 1;
    stream->unacknowledged += length;
    if (stream->unacknowledged >= (connection->localStreamWindow / 4 < OGCoreH2StreamUpdateThreshold ? connection->localStreamWindow / 4 : OGCoreH2StreamUpdateThreshold)) {
        if (!OGCoreH2WriteWindowUpdate(connection, stream->id, (uint32_t)stream->unacknowledged)) return 0;
        stream->unacknowledged = 0;
    }
    return 1;
}

static void OGCoreH2Report(OGCoreH2Connection *connection, int32_t streamID, OGCoreH2Event event)
{
    if (connection->observer) connection->observer(connection->observerContext, streamID, event);
}

static void OGCoreH2Reject(OGCoreH2Connection *connection, OGCoreH2Stream *stream)
{
    int32_t streamID = stream->id;
    if (!connection->observer) {
        connection->failed = 1;
        return;
    }
    if (!stream->reset) {
        uint8_t code[4] = {0, 0, 0, 8};
        OGCoreH2WriteFrame(connection, OGCoreH2FrameReset, 0, streamID, code, 4);
    }
    OGCoreH2Remove(connection, stream);
    OGCoreH2Report(connection, streamID, OGCoreH2EventRejected);
}

static void OGCoreH2ReapDiscarded(OGCoreH2Connection *connection, OGCoreH2Stream *stream)
{
    int32_t streamID = stream->id;
    if (!stream->discard) {
        OGCoreH2Report(connection, streamID, OGCoreH2EventUpdated);
        return;
    }
    if (!stream->reset && !(stream->localClosed && stream->remoteClosed)) return;
    OGCoreH2Remove(connection, stream);
    OGCoreH2Report(connection, streamID, OGCoreH2EventCompleted);
}

static int OGCoreH2HeaderField(void *context, const char *name, size_t nameLength, const char *value, size_t valueLength)
{
    OGCoreH2Stream *stream = context;
    char number[16];
    if (!stream) return 1;
    if (valueLength >= sizeof(number)) return 1;
    memcpy(number, value, valueLength);
    number[valueLength] = 0;
    if (nameLength == 7 && memcmp(name, ":status", 7) == 0) stream->status = atoi(number);
    else if (nameLength == 11 && memcmp(name, "grpc-status", 11) == 0) stream->grpcStatus = atoi(number);
    return 1;
}

static int OGCoreH2FinishHeaders(OGCoreH2Connection *connection)
{
    OGCoreH2Stream *stream = OGCoreH2Find(connection, connection->headerStreamID);
    if (!OGCoreHPACKDecode(connection->decoder, connection->headerBlock, connection->headerBlockLength, OGCoreH2HeaderField, stream)) return 0;
    connection->headerBlockLength = 0;
    connection->headerStreamID = 0;
    if (stream) {
        if (connection->headerEndStream) stream->remoteClosed = 1;
        if (stream->discard && stream->status != 0 && stream->status != 200) OGCoreH2Reject(connection, stream);
        else OGCoreH2ReapDiscarded(connection, stream);
    }
    return 1;
}

static int OGCoreH2AppendHeaderBlock(OGCoreH2Connection *connection, const uint8_t *bytes, size_t length)
{
    uint8_t *block;
    if (connection->headerBlockLength + length > OGCoreH2HeaderBlockLimit) return 0;
    block = realloc(connection->headerBlock, connection->headerBlockLength + length + 1);
    if (!block) return 0;
    connection->headerBlock = block;
    memcpy(block + connection->headerBlockLength, bytes, length);
    connection->headerBlockLength += length;
    return 1;
}

static int OGCoreH2StoreData(OGCoreH2Connection *connection, OGCoreH2Stream *stream, const uint8_t *bytes, size_t length)
{
    if (!length) return 1;
    if (stream->start == stream->end) stream->start = stream->end = 0;
    if (stream->capacity - stream->end < length) {
        size_t used = stream->end - stream->start;
        if (stream->start && stream->capacity - used >= length) {
            memmove(stream->buffer, stream->buffer + stream->start, used);
        } else {
            size_t capacity = stream->capacity ? stream->capacity : 32768;
            uint8_t *buffer;
            while (capacity - used < length) capacity *= 2;
            if (capacity > (size_t)connection->localStreamWindow * 2 + 65536) return 0;
            buffer = malloc(capacity);
            if (!buffer) return 0;
            if (used) memcpy(buffer, stream->buffer + stream->start, used);
            free(stream->buffer);
            stream->buffer = buffer;
            stream->capacity = capacity;
        }
        stream->start = 0;
        stream->end = used;
    }
    memcpy(stream->buffer + stream->end, bytes, length);
    stream->end += length;
    return 1;
}

static int OGCoreH2ProcessFrame(OGCoreH2Connection *connection, uint8_t type, uint8_t flags, int32_t streamID, const uint8_t *payload, size_t length)
{
    OGCoreH2Stream *stream;
    if (connection->headerStreamID && type != OGCoreH2FrameContinuation) return 0;
    switch (type) {
        case OGCoreH2FrameData: {
            size_t padding = 0;
            size_t offset = 0;
            if (!streamID) return 0;
            if (flags & OGCoreH2FlagPadded) {
                if (!length) return 0;
                padding = payload[0];
                offset = 1;
            }
            if (offset + padding > length) return 0;
            stream = OGCoreH2Find(connection, streamID);
            if (!stream || stream->reset || stream->discard) {
                if (!OGCoreH2Acknowledge(connection, NULL, length)) return 0;
            } else {
                if (!OGCoreH2StoreData(connection, stream, payload + offset, length - offset - padding)) return 0;
                if (!OGCoreH2Acknowledge(connection, stream, offset + padding)) return 0;
            }
            if (stream && (flags & OGCoreH2FlagEndStream)) stream->remoteClosed = 1;
            if (stream) OGCoreH2ReapDiscarded(connection, stream);
            return 1;
        }
        case OGCoreH2FrameHeaders: {
            size_t padding = 0;
            size_t offset = 0;
            if (!streamID) return 0;
            if (flags & OGCoreH2FlagPadded) {
                if (!length) return 0;
                padding = payload[0];
                offset = 1;
            }
            if (flags & OGCoreH2FlagPriority) offset += 5;
            if (offset + padding > length) return 0;
            connection->headerStreamID = streamID;
            connection->headerEndStream = (flags & OGCoreH2FlagEndStream) != 0;
            connection->headerBlockLength = 0;
            if (!OGCoreH2AppendHeaderBlock(connection, payload + offset, length - offset - padding)) return 0;
            return (flags & OGCoreH2FlagEndHeaders) ? OGCoreH2FinishHeaders(connection) : 1;
        }
        case OGCoreH2FrameContinuation:
            if (!connection->headerStreamID || streamID != connection->headerStreamID) return 0;
            if (!OGCoreH2AppendHeaderBlock(connection, payload, length)) return 0;
            return (flags & OGCoreH2FlagEndHeaders) ? OGCoreH2FinishHeaders(connection) : 1;
        case OGCoreH2FrameReset:
            if (!streamID || length != 4) return 0;
            stream = OGCoreH2Find(connection, streamID);
            if (stream) {
                stream->reset = 1;
                if (!stream->discard) OGCoreH2Report(connection, streamID, OGCoreH2EventUpdated);
                else if (connection->observer) OGCoreH2Reject(connection, stream);
                else {
                    connection->failed = 1;
                    OGCoreH2Remove(connection, stream);
                }
            }
            return 1;
        case OGCoreH2FrameSettings:
            if (streamID) return 0;
            if (flags & OGCoreH2FlagAck) return length == 0;
            if (length % 6) return 0;
            for (size_t i = 0; i < length; i += 6) {
                uint16_t identifier = (uint16_t)((payload[i] << 8) | payload[i + 1]);
                uint32_t value = OGCoreH2Read32(payload + i + 2);
                if (identifier == 0x4) {
                    if (value > 0x7fffffff) return 0;
                    for (size_t s = 0; s < connection->streamCount; s++) connection->streams[s]->sendWindow += (int64_t)value - connection->peerInitialWindow;
                    connection->peerInitialWindow = value;
                } else if (identifier == 0x5) {
                    if (value < OGCoreH2DefaultFrameSize || value > OGCoreH2MaximumFrameSize) return 0;
                    connection->peerMaxFrameSize = value;
                } else if (identifier == 0x3) {
                    connection->peerMaxConcurrentStreams = value;
                }
            }
            return OGCoreH2WriteFrame(connection, OGCoreH2FrameSettings, OGCoreH2FlagAck, 0, NULL, 0);
        case OGCoreH2FramePing:
            if (streamID || length != 8) return 0;
            if (flags & OGCoreH2FlagAck) {
                if (connection->pingOutstanding && memcmp(payload, connection->pingPayload, 8) == 0) connection->pingOutstanding = 0;
                return 1;
            }
            return OGCoreH2WriteFrame(connection, OGCoreH2FramePing, OGCoreH2FlagAck, 0, payload, 8);
        case OGCoreH2FrameGoAway:
            if (streamID || length < 8) return 0;
            connection->goAway = 1;
            connection->lastStreamID = (int32_t)(OGCoreH2Read32(payload) & 0x7fffffff);
            for (size_t i = connection->streamCount; i > 0; i--) {
                stream = connection->streams[i - 1];
                if (stream->id <= connection->lastStreamID) continue;
                stream->reset = 1;
                if (stream->discard && connection->observer) OGCoreH2Reject(connection, stream);
                else OGCoreH2Report(connection, stream->id, OGCoreH2EventUpdated);
            }
            return 1;
        case OGCoreH2FrameWindowUpdate: {
            uint32_t increment;
            if (length != 4) return 0;
            increment = OGCoreH2Read32(payload) & 0x7fffffff;
            if (!increment) return streamID != 0;
            if (!streamID) {
                connection->sendWindow += increment;
            } else if ((stream = OGCoreH2Find(connection, streamID))) {
                stream->sendWindow += increment;
            }
            return 1;
        }
        case OGCoreH2FramePushPromise:
            return 0;
        default:
            return 1;
    }
}

static int OGCoreH2ProcessInput(OGCoreH2Connection *connection)
{
    for (;;) {
        size_t available = connection->inputEnd - connection->inputStart;
        const uint8_t *frame = connection->input + connection->inputStart;
        size_t length;
        if (available < 9) break;
        length = ((size_t)frame[0] << 16) | ((size_t)frame[1] << 8) | frame[2];
        if (length > OGCoreH2DefaultFrameSize) return 0;
        if (available < 9 + length) break;
        connection->inputStart += 9 + length;
        if (!OGCoreH2ProcessFrame(connection, frame[3], frame[4], (int32_t)(OGCoreH2Read32(frame + 5) & 0x7fffffff), frame + 9, length)) return 0;
        if (connection->failed) return 0;
    }
    if (connection->inputStart == connection->inputEnd) {
        connection->inputStart = connection->inputEnd = 0;
    } else if (connection->inputStart) {
        memmove(connection->input, connection->input + connection->inputStart, connection->inputEnd - connection->inputStart);
        connection->inputEnd -= connection->inputStart;
        connection->inputStart = 0;
    }
    return 1;
}

int OGCoreH2Pump(OGCoreH2Connection *connection)
{
    ssize_t received;
    if (connection->failed) return -1;
    received = connection->stream.read(connection->stream.context, connection->input + connection->inputEnd, connection->inputCapacity - connection->inputEnd);
    if (received == OGCoreStreamAgain) return OGCoreStreamAgain;
    if (received == 0) {
        connection->failed = 1;
        return 0;
    }
    if (received < 0) {
        connection->failed = 1;
        return -1;
    }
    connection->inputEnd += (size_t)received;
    connection->lastReceived = OGCoreH2Now();
    if (!OGCoreH2ProcessInput(connection)) {
        connection->failed = 1;
        return -1;
    }
    return 1;
}

int32_t OGCoreH2Request(OGCoreH2Connection *connection, const OGCoreH2Header *headers, size_t count, int endStream, int discardResponse)
{
    size_t capacity = 64;
    size_t length = 0;
    uint8_t *block;
    OGCoreH2Stream *stream;
    int32_t streamID;
    size_t offset = 0;
    if (connection->failed || connection->goAway || connection->nextStreamID <= 0) return -1;
    while (OGCoreH2ActiveStreams(connection) >= connection->peerMaxConcurrentStreams) {
        int pumped = OGCoreH2Pump(connection);
        if (pumped == 0 || pumped == -1) return -1;
    }
    for (size_t i = 0; i < count; i++) capacity += strlen(headers[i].name) + strlen(headers[i].value) + 16;
    block = malloc(capacity);
    if (!block) return -1;
    for (size_t i = 0; i < count; i++) {
        size_t written = OGCoreHPACKEncodeField(block + length, capacity - length, headers[i].name, strlen(headers[i].name), headers[i].value, strlen(headers[i].value));
        if (!written) {
            free(block);
            return -1;
        }
        length += written;
    }
    if (connection->streamCount == connection->streamCapacity) {
        size_t streamCapacity = connection->streamCapacity ? connection->streamCapacity * 2 : 8;
        OGCoreH2Stream **streams = realloc(connection->streams, streamCapacity * sizeof(*streams));
        if (!streams) {
            free(block);
            return -1;
        }
        connection->streams = streams;
        connection->streamCapacity = streamCapacity;
    }
    stream = calloc(1, sizeof(*stream));
    if (!stream) {
        free(block);
        return -1;
    }
    streamID = connection->nextStreamID;
    connection->nextStreamID += 2;
    stream->id = streamID;
    stream->sendWindow = connection->peerInitialWindow;
    stream->grpcStatus = -1;
    stream->discard = discardResponse;
    stream->localClosed = endStream;
    connection->streams[connection->streamCount++] = stream;
    do {
        size_t chunk = length - offset > connection->peerMaxFrameSize ? connection->peerMaxFrameSize : length - offset;
        uint8_t type = offset == 0 ? OGCoreH2FrameHeaders : OGCoreH2FrameContinuation;
        uint8_t flags = (uint8_t)((offset + chunk == length ? OGCoreH2FlagEndHeaders : 0) | (offset == 0 && endStream ? OGCoreH2FlagEndStream : 0));
        if (!OGCoreH2WriteFrame(connection, type, flags, streamID, block + offset, chunk)) {
            free(block);
            return -1;
        }
        offset += chunk;
    } while (offset < length);
    free(block);
    return streamID;
}

int OGCoreH2Send(OGCoreH2Connection *connection, int32_t streamID, const uint8_t *bytes, size_t length, int endStream)
{
    size_t offset = 0;
    OGCoreH2Stream *stream = OGCoreH2Find(connection, streamID);
    if (!stream || stream->localClosed || stream->reset || connection->failed) return 0;
    while (offset < length || (endStream && !stream->localClosed)) {
        size_t remaining = length - offset;
        int64_t window = stream->sendWindow < connection->sendWindow ? stream->sendWindow : connection->sendWindow;
        size_t chunk = remaining;
        int last;
        if (chunk > connection->peerMaxFrameSize) chunk = connection->peerMaxFrameSize;
        if (remaining && window <= 0) {
            int pumped = OGCoreH2Pump(connection);
            if (pumped == 0 || pumped == -1) return 0;
            stream = OGCoreH2Find(connection, streamID);
            if (!stream || stream->reset) return 0;
            continue;
        }
        if (remaining && (int64_t)chunk > window) chunk = (size_t)window;
        last = endStream && offset + chunk == length;
        if (!OGCoreH2WriteFrame(connection, OGCoreH2FrameData, last ? OGCoreH2FlagEndStream : 0, streamID, bytes + offset, chunk)) return 0;
        stream->sendWindow -= (int64_t)chunk;
        connection->sendWindow -= (int64_t)chunk;
        offset += chunk;
        if (last) {
            stream->localClosed = 1;
            OGCoreH2ReapDiscarded(connection, stream);
            break;
        }
    }
    return 1;
}

ssize_t OGCoreH2Receive(OGCoreH2Connection *connection, int32_t streamID, uint8_t *bytes, size_t capacity)
{
    OGCoreH2Stream *stream = OGCoreH2Find(connection, streamID);
    size_t available;
    if (!stream) return -1;
    available = stream->end - stream->start;
    if (available) {
        size_t count = available < capacity ? available : capacity;
        memcpy(bytes, stream->buffer + stream->start, count);
        stream->start += count;
        if (!OGCoreH2Acknowledge(connection, stream, count)) return -1;
        return (ssize_t)count;
    }
    if (stream->reset) return -1;
    if (stream->remoteClosed) return 0;
    return connection->failed ? -1 : OGCoreStreamAgain;
}

int OGCoreH2Status(OGCoreH2Connection *connection, int32_t streamID)
{
    OGCoreH2Stream *stream = OGCoreH2Find(connection, streamID);
    return stream ? stream->status : 0;
}

int OGCoreH2GRPCStatus(OGCoreH2Connection *connection, int32_t streamID)
{
    OGCoreH2Stream *stream = OGCoreH2Find(connection, streamID);
    return stream ? stream->grpcStatus : -1;
}

int OGCoreH2Buffered(OGCoreH2Connection *connection, int32_t streamID)
{
    OGCoreH2Stream *stream = OGCoreH2Find(connection, streamID);
    return stream && (stream->end > stream->start || stream->remoteClosed || stream->reset);
}

void OGCoreH2Close(OGCoreH2Connection *connection, int32_t streamID)
{
    OGCoreH2Stream *stream = OGCoreH2Find(connection, streamID);
    if (!stream) return;
    if (!stream->reset && !(stream->localClosed && stream->remoteClosed)) {
        uint8_t code[4] = {0, 0, 0, 8};
        OGCoreH2WriteFrame(connection, OGCoreH2FrameReset, 0, streamID, code, 4);
    }
    size_t unread = stream->end - stream->start;
    OGCoreH2Remove(connection, stream);
    if (unread) OGCoreH2Acknowledge(connection, NULL, unread);
}

int OGCoreH2Pending(OGCoreH2Connection *connection)
{
    return connection->stream.pending && connection->stream.pending(connection->stream.context);
}

int OGCoreH2SendPing(OGCoreH2Connection *connection)
{
    if (connection->failed) return 0;
    if (connection->pingOutstanding) return 1;
    for (int i = 0; i < 8; i++) connection->pingPayload[i] = (uint8_t)arc4random();
    if (!OGCoreH2WriteFrame(connection, OGCoreH2FramePing, 0, 0, connection->pingPayload, 8)) {
        connection->failed = 1;
        return 0;
    }
    connection->pingOutstanding = 1;
    connection->pingSentAt = OGCoreH2Now();
    return 1;
}

uint64_t OGCoreH2IdleMillis(OGCoreH2Connection *connection)
{
    uint64_t now = OGCoreH2Now();
    return now > connection->lastReceived ? now - connection->lastReceived : 0;
}

int64_t OGCoreH2PingAgeMillis(OGCoreH2Connection *connection)
{
    uint64_t now = OGCoreH2Now();
    if (!connection->pingOutstanding) return -1;
    return now > connection->pingSentAt ? (int64_t)(now - connection->pingSentAt) : 0;
}

int OGCoreH2Descriptor(OGCoreH2Connection *connection)
{
    return connection->stream.descriptor ? connection->stream.descriptor(connection->stream.context) : -1;
}

int OGCoreH2Failed(OGCoreH2Connection *connection)
{
    return connection->failed;
}

void OGCoreH2Observe(OGCoreH2Connection *connection, OGCoreH2Observer observer, void *context)
{
    connection->observer = observer;
    connection->observerContext = context;
}

int OGCoreH2Feed(OGCoreH2Connection *connection, const uint8_t *bytes, size_t length)
{
    if (connection->failed) return 0;
    connection->lastReceived = OGCoreH2Now();
    while (length) {
        size_t room = connection->inputCapacity - connection->inputEnd;
        size_t chunk = length < room ? length : room;
        if (!chunk) {
            connection->failed = 1;
            return 0;
        }
        memcpy(connection->input + connection->inputEnd, bytes, chunk);
        connection->inputEnd += chunk;
        bytes += chunk;
        length -= chunk;
        if (!OGCoreH2ProcessInput(connection)) {
            connection->failed = 1;
            return 0;
        }
    }
    return 1;
}

int64_t OGCoreH2SendWindow(OGCoreH2Connection *connection, int32_t streamID)
{
    OGCoreH2Stream *stream = OGCoreH2Find(connection, streamID);
    if (!stream || stream->reset || stream->localClosed || connection->failed) return -1;
    return stream->sendWindow < connection->sendWindow ? stream->sendWindow : connection->sendWindow;
}

int OGCoreH2CanOpen(OGCoreH2Connection *connection)
{
    return !connection->failed && !connection->goAway && connection->nextStreamID > 0 &&
        OGCoreH2ActiveStreams(connection) < connection->peerMaxConcurrentStreams;
}

size_t OGCoreH2ActiveCount(OGCoreH2Connection *connection)
{
    return OGCoreH2ActiveStreams(connection);
}
