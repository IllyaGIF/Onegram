#include "VLESSTransport.h"
#include "OGCoreH2.h"
#include "OGCoreHPACK.h"

#include <errno.h>
#include <poll.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/time.h>
#include <unistd.h>

enum {
    VLHTTP1HeadLimit = 16384,
    VLGRPCMessageLimit = 4194304,
    VLGRPCWriteChunk = 65536,
    VLRequestHeaderLimit = 48,
    VLUploadPipelineLimit = 16,
    VLReadChunk = 16384,
    VLPendingPostLimit = 262144
};

static char VLChromeAgentText[160];
static char VLFirefoxAgentText[160];
static char VLEdgeAgentText[192];
static pthread_once_t VLAgentOnce = PTHREAD_ONCE_INIT;

static void VLBuildUserAgents(void)
{
    struct timeval now;
    long days, chrome, firefox;
    gettimeofday(&now, NULL);
    days = (long)(now.tv_sec / 86400);
    chrome = 144 + (days - 20466 - 70) / 35;
    firefox = 128 + (days - 19933 - 42) / 30;
    if (chrome < 144) chrome = 144;
    if (firefox < 128) firefox = 128;
    snprintf(VLChromeAgentText, sizeof(VLChromeAgentText),
             "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/%ld.0.0.0 Safari/537.36", chrome);
    snprintf(VLFirefoxAgentText, sizeof(VLFirefoxAgentText),
             "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:%ld.0) Gecko/20100101 Firefox/%ld.0", firefox, firefox);
    snprintf(VLEdgeAgentText, sizeof(VLEdgeAgentText), "%s Edg/%ld.0.0.0", VLChromeAgentText, chrome);
}

const char *VLTransportUserAgent(const char *browser)
{
    pthread_once(&VLAgentOnce, VLBuildUserAgents);
    if (browser && !strcasecmp(browser, "firefox")) return VLFirefoxAgentText;
    if (browser && !strcasecmp(browser, "edge")) return VLEdgeAgentText;
    return VLChromeAgentText;
}

static uint64_t VLNowMillis(void)
{
    struct timeval now;
    gettimeofday(&now, NULL);
    return (uint64_t)now.tv_sec * 1000 + (uint64_t)now.tv_usec / 1000;
}
static const char VLBase62[] = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";

typedef struct {
    char *data;
    size_t length;
    size_t capacity;
    int failed;
} VLText;

typedef struct {
    char name[64];
    char *value;
} VLRequestHeader;

typedef struct {
    char method[16];
    VLText target;
    VLText cookies;
    VLRequestHeader headers[VLRequestHeaderLimit];
    int count;
    int failed;
} VLRequest;

typedef enum {
    VLHTTP1StateHead = 0,
    VLHTTP1StateLength,
    VLHTTP1StateChunkSize,
    VLHTTP1StateChunkData,
    VLHTTP1StateChunkEnd,
    VLHTTP1StateTrailer,
    VLHTTP1StateUntilClose,
    VLHTTP1StateDone
} VLHTTP1State;

typedef struct {
    VLHTTP1State state;
    char head[VLHTTP1HeadLimit];
    size_t headLength;
    char line[128];
    size_t lineLength;
    int status;
    uint64_t remaining;
} VLHTTP1Reader;

struct VLHTTPTransport {
    VLTransportOptions options;
    VLTransportOptions download;
    int split;
    OGCoreStream primary;
    VLTransportOpener opener;
    void *openerContext;
    OGCoreH2Connection *h2;
    OGCoreH2Connection *uploadH2;
    int32_t downStream;
    int32_t upStream;
    uint8_t *message;
    size_t messageLength;
    size_t messageCapacity;
    uint8_t *output;
    size_t outputStart;
    size_t outputEnd;
    size_t outputCapacity;
    char sessionID[256];
    uint64_t sequence;
    int32_t maxEachPost;
    uint8_t *pending;
    size_t pendingLength;
    size_t pendingCapacity;
    uint64_t lastPost;
    int32_t postInterval;
    VLHTTP1Reader downReader;
    OGCoreStream upload;
    int uploadOpen;
    VLHTTP1Reader uploadReader;
    int uploadResponses;
    int uploadHeadersSent;
    int downloadEnded;
    int failed;
    int pooled;
    VLMuxPool *uploadPool;
    VLMuxPool *downloadPool;
    VLMuxClient *uploadClient;
    VLMuxClient *downloadClient;
    VLMuxStream *downChannel;
    VLMuxStream *upChannel;
    VLTransportDialer dialer;
    void *dialerContext;
    int classic;
};

static uint32_t VLRandom(void)
{
    return arc4random();
}

static int32_t VLRangeRandom(VLRange range)
{
    if (range.to <= range.from) return range.from;
    return range.from + (int32_t)(VLRandom() % (uint32_t)(range.to - range.from + 1));
}

static void VLTextAppendBytes(VLText *text, const char *bytes, size_t length)
{
    if (text->failed) return;
    if (text->length + length + 1 > text->capacity) {
        size_t capacity = text->capacity ? text->capacity : 256;
        char *data;
        while (capacity < text->length + length + 1) capacity *= 2;
        data = realloc(text->data, capacity);
        if (!data) {
            text->failed = 1;
            return;
        }
        text->data = data;
        text->capacity = capacity;
    }
    if (length) memcpy(text->data + text->length, bytes, length);
    text->length += length;
    text->data[text->length] = 0;
}

static void VLTextAppend(VLText *text, const char *string)
{
    VLTextAppendBytes(text, string, strlen(string));
}

static void VLTextAppendRepeated(VLText *text, char character, size_t count)
{
    char block[64];
    memset(block, character, sizeof(block));
    while (count) {
        size_t chunk = count < sizeof(block) ? count : sizeof(block);
        VLTextAppendBytes(text, block, chunk);
        count -= chunk;
    }
}

static void VLTextFree(VLText *text)
{
    free(text->data);
    memset(text, 0, sizeof(*text));
}

static void VLAppendPathComponent(VLText *path, const char *component)
{
    if (!path->length || path->data[path->length - 1] != '/') VLTextAppend(path, "/");
    VLTextAppend(path, component);
}

static void VLBase64URL(const uint8_t *bytes, size_t length, VLText *out)
{
    static const char alphabet[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
    for (size_t i = 0; i < length; i += 3) {
        uint32_t value = (uint32_t)bytes[i] << 16;
        size_t remaining = length - i;
        char quad[4];
        size_t produced = remaining >= 3 ? 4 : remaining + 1;
        if (remaining > 1) value |= (uint32_t)bytes[i + 1] << 8;
        if (remaining > 2) value |= bytes[i + 2];
        quad[0] = alphabet[(value >> 18) & 63];
        quad[1] = alphabet[(value >> 12) & 63];
        quad[2] = alphabet[(value >> 6) & 63];
        quad[3] = alphabet[value & 63];
        VLTextAppendBytes(out, quad, produced);
    }
}

void VLTransportDefaultOptions(VLTransportOptions *options, VLTransportKind kind)
{
    memset(options, 0, sizeof(*options));
    options->kind = kind;
    strcpy(options->path, "/");
    options->mode = VLXHTTPModePacketUp;
    options->padding.from = 100;
    options->padding.to = 1000;
    options->paddingPlacement = VLPlacementQueryInHeader;
    strcpy(options->paddingKey, "x_padding");
    strcpy(options->paddingHeader, "X-Padding");
    options->maxEachPost.from = 1000000;
    options->maxEachPost.to = 1000000;
    strcpy(options->uplinkMethod, "POST");
    options->sessionPlacement = VLPlacementPath;
    options->seqPlacement = VLPlacementPath;
    options->dataPlacement = VLPlacementBody;
    strcpy(options->dataKey, "X-Data");
    VLMuxDefaultLimits(&options->mux);
    if (kind == VLTransportKindXHTTP) {
        options->minPostsInterval.from = 30;
        options->minPostsInterval.to = 30;
        options->keepAlive = 45;
        options->pingTimeout = 15;
    } else {
        memset(&options->mux, 0, sizeof(options->mux));
        options->mux.connections.from = options->mux.connections.to = 1;
        options->pingTimeout = 20;
    }
}

static void VLAppendEscapedSegment(VLText *out, const char *segment, size_t length)
{
    static const char hex[] = "0123456789ABCDEF";
    for (size_t i = 0; i < length; i++) {
        unsigned char c = (unsigned char)segment[i];
        if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') ||
            c == '-' || c == '.' || c == '_' || c == '~' || c == '!' || c == '$' || c == '&' || c == '\'' ||
            c == '(' || c == ')' || c == '*' || c == '+' || c == ',' || c == ';' || c == '=' || c == ':' || c == '@') {
            VLTextAppendBytes(out, (const char *)&c, 1);
        } else {
            char escaped[3] = {'%', hex[c >> 4], hex[c & 15]};
            VLTextAppendBytes(out, escaped, 3);
        }
    }
}

int VLTransportGRPCPath(const char *serviceName, int multi, char *out, size_t capacity)
{
    VLText path = {0};
    size_t length = serviceName ? strlen(serviceName) : 0;
    if (length == 0 || serviceName[0] != '/') {
        VLTextAppend(&path, "/");
        VLAppendEscapedSegment(&path, serviceName ? serviceName : "", length);
        VLTextAppend(&path, multi ? "/TunMulti" : "/Tun");
    } else {
        const char *last = strrchr(serviceName, '/');
        size_t lastIndex = (size_t)(last - serviceName);
        const char *ending = last + 1;
        const char *bar = strchr(ending, '|');
        size_t start = 1;
        if (lastIndex < 1) lastIndex = 1;
        VLTextAppend(&path, "/");
        while (start <= lastIndex) {
            const char *slash = memchr(serviceName + start, '/', lastIndex - start);
            size_t end = slash ? (size_t)(slash - serviceName) : lastIndex;
            VLAppendEscapedSegment(&path, serviceName + start, end - start);
            if (!slash) break;
            VLTextAppend(&path, "/");
            start = end + 1;
        }
        VLTextAppend(&path, "/");
        if (multi && bar) VLAppendEscapedSegment(&path, bar + 1, strlen(bar + 1));
        else VLAppendEscapedSegment(&path, ending, bar ? (size_t)(bar - ending) : strlen(ending));
    }
    if (path.failed || path.length + 1 > capacity) {
        VLTextFree(&path);
        return 0;
    }
    memcpy(out, path.data, path.length + 1);
    VLTextFree(&path);
    return 1;
}

static void VLRequestAdd(VLRequest *request, const char *name, const char *value)
{
    size_t nameLength = strlen(name);
    if (request->failed) return;
    for (int i = 0; i < request->count; i++) {
        if (strcasecmp(request->headers[i].name, name) == 0) {
            char *copy = strdup(value);
            if (!copy) {
                request->failed = 1;
                return;
            }
            free(request->headers[i].value);
            request->headers[i].value = copy;
            return;
        }
    }
    if (request->count == VLRequestHeaderLimit || nameLength >= sizeof(request->headers[0].name)) {
        request->failed = 1;
        return;
    }
    for (size_t i = 0; i <= nameLength; i++) {
        char c = name[i];
        request->headers[request->count].name[i] = (c >= 'A' && c <= 'Z') ? (char)(c + 32) : c;
    }
    request->headers[request->count].value = strdup(value);
    if (!request->headers[request->count].value) {
        request->failed = 1;
        return;
    }
    request->count++;
}

static int VLRequestHas(const VLRequest *request, const char *name)
{
    for (int i = 0; i < request->count; i++) {
        if (strcasecmp(request->headers[i].name, name) == 0) return 1;
    }
    return 0;
}

static void VLRequestAddCookie(VLRequest *request, const char *name, const char *value)
{
    if (request->cookies.length) VLTextAppend(&request->cookies, "; ");
    VLTextAppend(&request->cookies, name);
    VLTextAppend(&request->cookies, "=");
    VLTextAppend(&request->cookies, value);
}

static void VLRequestFree(VLRequest *request)
{
    for (int i = 0; i < request->count; i++) free(request->headers[i].value);
    VLTextFree(&request->target);
    VLTextFree(&request->cookies);
    memset(request, 0, sizeof(*request));
}

static void VLAppendQueryParameter(VLText *query, const char *key, const char *value)
{
    if (query->length) VLTextAppend(query, "&");
    VLAppendEscapedSegment(query, key, strlen(key));
    VLTextAppend(query, "=");
    VLAppendEscapedSegment(query, value, strlen(value));
}

static void VLGeneratePadding(const VLTransportOptions *options, size_t length, VLText *out)
{
    if (!options->paddingObfs || !options->paddingTokenish) {
        VLTextAppendRepeated(out, 'X', length);
        return;
    }
    size_t count = (length * 10 + 7) / 8;
    char adjust = 'X';
    if (!count) count = 1;
    for (size_t i = 0; i < count; i++) {
        char c = VLBase62[VLRandom() % 62];
        VLTextAppendBytes(out, &c, 1);
    }
    for (int iteration = 0; iteration < 150 && !out->failed; iteration++) {
        size_t encoded = OGCoreHuffmanEncodedLength(out->data, out->length);
        long difference = (long)encoded - (long)length;
        if (difference >= -2 && difference <= 2) break;
        if (difference < 0) {
            VLTextAppendBytes(out, &adjust, 1);
            adjust = adjust == 'X' ? 'Z' : 'X';
        } else {
            if (out->length <= 1) break;
            out->data[--out->length] = 0;
        }
    }
}

static int VLBuildXHTTPRequest(const VLTransportOptions *options, VLRequest *request, const char *method, const char *sessionID,
                               const char *sequence, int streamUpload, const uint8_t *headerPayload, size_t headerPayloadLength)
{
    const char *scheme = options->secure ? "https" : "http";
    VLText path = {0};
    VLText query = {0};
    VLText padding = {0};
    VLText value = {0};
    int userAgentGiven = 0;
    const char *browser = NULL;

    memset(request, 0, sizeof(*request));
    snprintf(request->method, sizeof(request->method), "%s", method);
    for (int i = 0; i < options->headerCount; i++) {
        if (strcasecmp(options->headerNames[i], "user-agent") == 0) {
            const char *agent = options->headerValues[i];
            if (strcmp(agent, "chrome") && strcmp(agent, "firefox") && strcmp(agent, "safari") && strcmp(agent, "edge")) userAgentGiven = 1;
            else {
                browser = agent;
                continue;
            }
        }
        VLRequestAdd(request, options->headerNames[i], options->headerValues[i]);
    }
    if (!userAgentGiven) {
        VLRequestAdd(request, "user-agent", VLTransportUserAgent(browser));
        VLRequestAdd(request, "accept-language", "en-US,en;q=0.9");
        VLRequestAdd(request, "sec-fetch-mode", "cors");
        VLRequestAdd(request, "sec-fetch-dest", "empty");
        VLRequestAdd(request, "sec-fetch-site", "same-origin");
        if (!VLRequestHas(request, "priority")) VLRequestAdd(request, "priority", "u=1, i");
    }

    if (headerPayload && headerPayloadLength) {
        VLText encoded = {0};
        size_t offset = 0;
        VLBase64URL(headerPayload, headerPayloadLength, &encoded);
        for (int index = 0; offset < encoded.length && !encoded.failed; index++) {
            size_t chunk = (size_t)VLRangeRandom(options->dataChunk);
            char name[96];
            char *piece;
            if (chunk < 64) chunk = 64;
            if (chunk > encoded.length - offset) chunk = encoded.length - offset;
            piece = malloc(chunk + 1);
            if (!piece) {
                request->failed = 1;
                break;
            }
            memcpy(piece, encoded.data + offset, chunk);
            piece[chunk] = 0;
            if (options->dataPlacement == VLPlacementCookie) {
                snprintf(name, sizeof(name), "%s_%d", options->dataKey, index);
                VLRequestAddCookie(request, name, piece);
            } else {
                snprintf(name, sizeof(name), "%s-%d", options->dataKey, index);
                VLRequestAdd(request, name, piece);
            }
            free(piece);
            offset += chunk;
        }
        VLTextFree(&encoded);
    }

    VLTextAppend(&path, options->path);
    if (options->query[0]) VLTextAppend(&query, options->query);

    VLGeneratePadding(options, (size_t)VLRangeRandom(options->padding), &padding);
    if (!options->paddingObfs || options->paddingPlacement == VLPlacementQueryInHeader) {
        const char *key = options->paddingObfs ? options->paddingKey : "x_padding";
        const char *header = options->paddingObfs ? options->paddingHeader : "Referer";
        VLTextAppend(&value, scheme);
        VLTextAppend(&value, "://");
        VLTextAppend(&value, options->authority);
        VLTextAppend(&value, path.data ? path.data : "/");
        VLTextAppend(&value, "?");
        VLTextAppend(&value, key);
        VLTextAppend(&value, "=");
        VLTextAppend(&value, padding.data ? padding.data : "");
        VLRequestAdd(request, header, value.data ? value.data : "");
    } else if (options->paddingPlacement == VLPlacementHeader) {
        VLRequestAdd(request, options->paddingHeader, padding.data ? padding.data : "");
    } else if (options->paddingPlacement == VLPlacementCookie) {
        VLRequestAddCookie(request, options->paddingKey, padding.data ? padding.data : "");
    } else if (options->paddingPlacement == VLPlacementQuery) {
        VLAppendQueryParameter(&query, options->paddingKey, padding.data ? padding.data : "");
    }

    if (sessionID && sessionID[0]) {
        switch (options->sessionPlacement) {
            case VLPlacementQuery: VLAppendQueryParameter(&query, options->sessionKey, sessionID); break;
            case VLPlacementHeader: VLRequestAdd(request, options->sessionKey, sessionID); break;
            case VLPlacementCookie: VLRequestAddCookie(request, options->sessionKey, sessionID); break;
            default: VLAppendPathComponent(&path, sessionID); break;
        }
    }
    if (sequence && sequence[0]) {
        switch (options->seqPlacement) {
            case VLPlacementQuery: VLAppendQueryParameter(&query, options->seqKey, sequence); break;
            case VLPlacementHeader: VLRequestAdd(request, options->seqKey, sequence); break;
            case VLPlacementCookie: VLRequestAddCookie(request, options->seqKey, sequence); break;
            default: VLAppendPathComponent(&path, sequence); break;
        }
    }
    if (streamUpload && !options->noGRPCHeader) VLRequestAdd(request, "content-type", "application/grpc");
    if (request->cookies.length) VLRequestAdd(request, "cookie", request->cookies.data);

    VLTextAppend(&request->target, path.data ? path.data : "/");
    if (query.length) {
        VLTextAppend(&request->target, "?");
        VLTextAppend(&request->target, query.data);
    }
    if (path.failed || query.failed || padding.failed || value.failed || request->target.failed || request->cookies.failed) request->failed = 1;
    VLTextFree(&path);
    VLTextFree(&query);
    VLTextFree(&padding);
    VLTextFree(&value);
    return !request->failed;
}

static size_t VLRequestFields(const VLTransportOptions *options, VLRequest *request, const char *contentLength, OGCoreH2Header *headers)
{
    size_t count = 0;
    headers[count].name = ":method"; headers[count++].value = request->method;
    headers[count].name = ":scheme"; headers[count++].value = options->secure ? "https" : "http";
    headers[count].name = ":authority"; headers[count++].value = options->authority;
    headers[count].name = ":path"; headers[count++].value = request->target.data;
    for (int i = 0; i < request->count; i++) {
        headers[count].name = request->headers[i].name;
        headers[count++].value = request->headers[i].value;
    }
    if (contentLength) {
        headers[count].name = "content-length";
        headers[count++].value = contentLength;
    }
    return count;
}

static int32_t VLRequestH2(OGCoreH2Connection *connection, const VLTransportOptions *options, VLRequest *request, int endStream, int discard, const char *contentLength)
{
    OGCoreH2Header headers[VLRequestHeaderLimit + 5];
    size_t count = VLRequestFields(options, request, contentLength, headers);
    return OGCoreH2Request(connection, headers, count, endStream, discard);
}

static VLMuxClient *VLAcquireClient(VLHTTPTransport *transport, VLMuxPool *pool, int download)
{
    for (int attempt = 0; attempt < 3; attempt++) {
        int dial = 0;
        VLMuxClient *client = VLMuxPoolAcquire(pool, &dial);
        if (!client) return NULL;
        if (dial) {
            OGCoreStream stream;
            int dialed = transport->dialer(transport->dialerContext, download, &stream);
            if (dialed > 0 && VLMuxClientAttach(client, &stream)) return client;
            if (dialed <= 0) VLMuxClientAbandon(client);
            if (dialed < 0) transport->classic = 1;
            VLMuxClientRelease(client);
            return NULL;
        }
        if (VLMuxClientAwait(client)) return client;
        VLMuxClientRelease(client);
    }
    return NULL;
}

static VLMuxStream *VLRequestPooled(VLMuxClient *client, VLMuxStream *leader, const VLTransportOptions *options, VLRequest *request, int endStream)
{
    OGCoreH2Header headers[VLRequestHeaderLimit + 5];
    size_t count = VLRequestFields(options, request, NULL, headers);
    return VLMuxOpen(client, leader, headers, count, endStream);
}

static OGCoreH2Connection *VLUploadH2(VLHTTPTransport *transport)
{
    return transport->split ? transport->uploadH2 : transport->h2;
}

static void VLPumpUploadH2(VLHTTPTransport *transport)
{
    struct pollfd item;
    if (!transport->split || !transport->uploadH2) return;
    item.fd = OGCoreH2Descriptor(transport->uploadH2);
    item.events = POLLIN;
    item.revents = 0;
    while (OGCoreH2Pending(transport->uploadH2) || (item.fd >= 0 && poll(&item, 1, 0) > 0)) {
        int pumped = OGCoreH2Pump(transport->uploadH2);
        if (pumped == 0 || pumped == -1) {
            transport->failed = 1;
            return;
        }
        if (pumped == OGCoreStreamAgain) return;
        item.revents = 0;
    }
}

static int VLWriteH1Request(OGCoreStream *stream, VLRequest *request, const char *authority, const char *framing,
                            const uint8_t *body, size_t bodyLength)
{
    VLText text = {0};
    int written;
    VLTextAppend(&text, request->method);
    VLTextAppend(&text, " ");
    VLTextAppend(&text, request->target.data);
    VLTextAppend(&text, " HTTP/1.1\r\nHost: ");
    VLTextAppend(&text, authority);
    VLTextAppend(&text, "\r\n");
    for (int i = 0; i < request->count; i++) {
        VLTextAppend(&text, request->headers[i].name);
        VLTextAppend(&text, ": ");
        VLTextAppend(&text, request->headers[i].value);
        VLTextAppend(&text, "\r\n");
    }
    if (framing) VLTextAppend(&text, framing);
    VLTextAppend(&text, "\r\n");
    if (bodyLength) VLTextAppendBytes(&text, (const char *)body, bodyLength);
    written = !text.failed && stream->write(stream->context, (const uint8_t *)text.data, text.length);
    VLTextFree(&text);
    return written;
}

static void VLHTTP1Reset(VLHTTP1Reader *reader)
{
    reader->state = VLHTTP1StateHead;
    reader->headLength = 0;
    reader->lineLength = 0;
    reader->status = 0;
    reader->remaining = 0;
}

static int VLHTTP1ParseHead(VLHTTP1Reader *reader)
{
    char *cursor;
    int chunked = 0;
    long long length = -1;
    reader->head[reader->headLength] = 0;
    if (memchr(reader->head, 0, reader->headLength)) return 0;
    if (strncmp(reader->head, "HTTP/1.", 7) != 0 || !(cursor = strchr(reader->head, ' '))) return 0;
    reader->status = atoi(cursor + 1);
    for (char *line = strstr(reader->head, "\r\n"); line && line[2] && !(line[2] == '\r' && line[3] == '\n'); line = strstr(line + 2, "\r\n")) {
        char *name = line + 2;
        char *colon = strchr(name, ':');
        char *end = strstr(name, "\r\n");
        if (!colon || !end || colon > end) continue;
        char *value = colon + 1;
        while (*value == ' ' || *value == '\t') value++;
        if ((size_t)(colon - name) == 17 && strncasecmp(name, "transfer-encoding", 17) == 0) {
            for (char *p = value; p < end - 6; p++) {
                if (strncasecmp(p, "chunked", 7) == 0) chunked = 1;
            }
        } else if ((size_t)(colon - name) == 14 && strncasecmp(name, "content-length", 14) == 0) {
            length = strtoll(value, NULL, 10);
        }
    }
    if (chunked) reader->state = VLHTTP1StateChunkSize;
    else if (length >= 0) {
        reader->remaining = (uint64_t)length;
        reader->state = length ? VLHTTP1StateLength : VLHTTP1StateDone;
    } else if (reader->status == 204 || reader->status == 304 || (reader->status >= 100 && reader->status < 200)) {
        reader->state = VLHTTP1StateDone;
    } else {
        reader->state = VLHTTP1StateUntilClose;
    }
    reader->lineLength = 0;
    return 1;
}

typedef int (*VLHTTP1BodySink)(void *context, const uint8_t *bytes, size_t length);

static size_t VLHTTP1Feed(VLHTTP1Reader *reader, const uint8_t *bytes, size_t length, VLHTTP1BodySink sink, void *context, int *error)
{
    size_t offset = 0;
    *error = 0;
    while (offset < length && reader->state != VLHTTP1StateDone) {
        switch (reader->state) {
            case VLHTTP1StateHead:
                if (reader->headLength + 1 >= sizeof(reader->head)) { *error = 1; return offset; }
                reader->head[reader->headLength++] = (char)bytes[offset++];
                if (reader->headLength >= 4 && memcmp(reader->head + reader->headLength - 4, "\r\n\r\n", 4) == 0) {
                    if (!VLHTTP1ParseHead(reader)) { *error = 1; return offset; }
                    if (reader->status == 100) VLHTTP1Reset(reader);
                }
                break;
            case VLHTTP1StateLength: {
                size_t chunk = length - offset;
                if (chunk > reader->remaining) chunk = (size_t)reader->remaining;
                if (sink && !sink(context, bytes + offset, chunk)) { *error = 1; return offset; }
                offset += chunk;
                reader->remaining -= chunk;
                if (!reader->remaining) reader->state = VLHTTP1StateDone;
                break;
            }
            case VLHTTP1StateUntilClose:
                if (sink && !sink(context, bytes + offset, length - offset)) { *error = 1; return offset; }
                offset = length;
                break;
            case VLHTTP1StateChunkSize:
            case VLHTTP1StateTrailer: {
                char c = (char)bytes[offset++];
                if (reader->lineLength + 1 >= sizeof(reader->line)) { *error = 1; return offset; }
                reader->line[reader->lineLength++] = c;
                if (reader->lineLength >= 2 && reader->line[reader->lineLength - 2] == '\r' && c == '\n') {
                    reader->line[reader->lineLength - 2] = 0;
                    if (reader->state == VLHTTP1StateTrailer) {
                        if (reader->lineLength == 2) reader->state = VLHTTP1StateDone;
                    } else {
                        char *end;
                        unsigned long long size = strtoull(reader->line, &end, 16);
                        if (end == reader->line) { *error = 1; return offset; }
                        reader->remaining = size;
                        reader->state = size ? VLHTTP1StateChunkData : VLHTTP1StateTrailer;
                    }
                    reader->lineLength = 0;
                }
                break;
            }
            case VLHTTP1StateChunkData: {
                size_t chunk = length - offset;
                if (chunk > reader->remaining) chunk = (size_t)reader->remaining;
                if (sink && !sink(context, bytes + offset, chunk)) { *error = 1; return offset; }
                offset += chunk;
                reader->remaining -= chunk;
                if (!reader->remaining) {
                    reader->state = VLHTTP1StateChunkEnd;
                    reader->lineLength = 0;
                }
                break;
            }
            case VLHTTP1StateChunkEnd: {
                char c = (char)bytes[offset++];
                reader->line[reader->lineLength++] = c;
                if (reader->lineLength == 2) {
                    if (reader->line[0] != '\r' || reader->line[1] != '\n') { *error = 1; return offset; }
                    reader->state = VLHTTP1StateChunkSize;
                    reader->lineLength = 0;
                }
                break;
            }
            default:
                break;
        }
    }
    return offset;
}

static int VLOutputAppend(void *context, const uint8_t *bytes, size_t length)
{
    VLHTTPTransport *transport = context;
    if (!length) return 1;
    if (transport->outputStart == transport->outputEnd) transport->outputStart = transport->outputEnd = 0;
    if (transport->outputCapacity - transport->outputEnd < length) {
        size_t used = transport->outputEnd - transport->outputStart;
        size_t capacity = transport->outputCapacity ? transport->outputCapacity : 32768;
        uint8_t *buffer;
        while (capacity < used + length) capacity *= 2;
        buffer = malloc(capacity);
        if (!buffer) return 0;
        if (used) memcpy(buffer, transport->output + transport->outputStart, used);
        free(transport->output);
        transport->output = buffer;
        transport->outputCapacity = capacity;
        transport->outputStart = 0;
        transport->outputEnd = used;
    }
    memcpy(transport->output + transport->outputEnd, bytes, length);
    transport->outputEnd += length;
    return 1;
}

static int VLGRPCConsume(VLHTTPTransport *transport, const uint8_t *bytes, size_t length)
{
    if (transport->messageLength + length > transport->messageCapacity) {
        size_t capacity = transport->messageCapacity ? transport->messageCapacity : 32768;
        uint8_t *message;
        while (capacity < transport->messageLength + length) capacity *= 2;
        if (capacity > VLGRPCMessageLimit + 5 + 65536) return 0;
        message = realloc(transport->message, capacity);
        if (!message) return 0;
        transport->message = message;
        transport->messageCapacity = capacity;
    }
    memcpy(transport->message + transport->messageLength, bytes, length);
    transport->messageLength += length;
    for (;;) {
        size_t size, offset = 5;
        if (transport->messageLength < 5) break;
        if (transport->message[0] != 0) return 0;
        size = ((size_t)transport->message[1] << 24) | ((size_t)transport->message[2] << 16) | ((size_t)transport->message[3] << 8) | transport->message[4];
        if (size > VLGRPCMessageLimit) return 0;
        if (transport->messageLength < 5 + size) break;
        while (offset < 5 + size) {
            uint64_t key = 0, fieldLength = 0;
            int shift = 0;
            uint8_t byte;
            do {
                if (offset >= 5 + size || shift > 63) return 0;
                byte = transport->message[offset++];
                key |= (uint64_t)(byte & 127) << shift;
                shift += 7;
            } while (byte & 128);
            switch (key & 7) {
                case 0:
                    do {
                        if (offset >= 5 + size) return 0;
                    } while (transport->message[offset++] & 128);
                    break;
                case 1:
                    offset += 8;
                    break;
                case 5:
                    offset += 4;
                    break;
                case 2:
                    shift = 0;
                    do {
                        if (offset >= 5 + size || shift > 63) return 0;
                        byte = transport->message[offset++];
                        fieldLength |= (uint64_t)(byte & 127) << shift;
                        shift += 7;
                    } while (byte & 128);
                    if (fieldLength > 5 + size - offset) return 0;
                    if ((key >> 3) == 1 && !VLOutputAppend(transport, transport->message + offset, (size_t)fieldLength)) return 0;
                    offset += (size_t)fieldLength;
                    break;
                default:
                    return 0;
            }
            if (offset > 5 + size) return 0;
        }
        memmove(transport->message, transport->message + 5 + size, transport->messageLength - 5 - size);
        transport->messageLength -= 5 + size;
    }
    return 1;
}

static void VLGenerateSessionID(VLHTTPTransport *transport)
{
    const VLTransportOptions *options = &transport->options;
    size_t length = (size_t)VLRangeRandom(options->sessionLength);
    size_t tableLength = strlen(options->sessionTable);
    if (tableLength && length) {
        if (length >= sizeof(transport->sessionID)) length = sizeof(transport->sessionID) - 1;
        for (size_t i = 0; i < length; i++) transport->sessionID[i] = options->sessionTable[VLRandom() % tableLength];
        transport->sessionID[length] = 0;
    } else {
        uint8_t uuid[16];
        for (size_t i = 0; i < sizeof(uuid); i += 4) {
            uint32_t value = VLRandom();
            memcpy(uuid + i, &value, 4);
        }
        uuid[6] = (uint8_t)((uuid[6] & 0x0f) | 0x40);
        uuid[8] = (uint8_t)((uuid[8] & 0x3f) | 0x80);
        snprintf(transport->sessionID, sizeof(transport->sessionID),
                 "%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x",
                 uuid[0], uuid[1], uuid[2], uuid[3], uuid[4], uuid[5], uuid[6], uuid[7],
                 uuid[8], uuid[9], uuid[10], uuid[11], uuid[12], uuid[13], uuid[14], uuid[15]);
    }
}

static int VLStartGRPC(VLHTTPTransport *transport)
{
    const VLTransportOptions *options = &transport->options;
    OGCoreH2Header headers[7];
    const char *agent = options->userAgent[0] ? options->userAgent : VLTransportUserAgent(NULL);
    size_t count = 0;
    if (transport->pooled) {
        transport->downloadClient = VLAcquireClient(transport, transport->uploadPool, 0);
        if (!transport->downloadClient) return 0;
    } else {
        transport->h2 = OGCoreH2CreateWithWindow(&transport->primary, 0, options->streamWindow);
        if (!transport->h2) return 0;
    }
    headers[count].name = ":method"; headers[count++].value = "POST";
    headers[count].name = ":scheme"; headers[count++].value = options->secure ? "https" : "http";
    headers[count].name = ":path"; headers[count++].value = options->grpcPath;
    headers[count].name = ":authority"; headers[count++].value = options->authority;
    headers[count].name = "content-type"; headers[count++].value = "application/grpc";
    headers[count].name = "te"; headers[count++].value = "trailers";
    headers[count].name = "user-agent"; headers[count++].value = agent;
    if (transport->pooled) {
        VLMuxClientSpend(transport->downloadClient);
        transport->downChannel = VLMuxOpen(transport->downloadClient, NULL, headers, count, 0);
        return transport->downChannel != NULL;
    }
    transport->downStream = OGCoreH2Request(transport->h2, headers, count, 0, 0);
    return transport->downStream > 0;
}

static int VLOpenUpload(VLHTTPTransport *transport)
{
    if (transport->uploadOpen) return 1;
    if (!transport->opener || !transport->opener(transport->openerContext, &transport->upload)) return 0;
    transport->uploadOpen = 1;
    transport->uploadResponses = 0;
    transport->uploadHeadersSent = 0;
    VLHTTP1Reset(&transport->uploadReader);
    return 1;
}

static void VLCloseUpload(VLHTTPTransport *transport)
{
    if (!transport->uploadOpen) return;
    if (transport->upload.close) transport->upload.close(transport->upload.context);
    transport->uploadOpen = 0;
}

static int VLStartPooledXHTTP(VLHTTPTransport *transport)
{
    const VLTransportOptions *options = &transport->options;
    const VLTransportOptions *download = &transport->download;
    VLRequest request;
    int started = 0;
    memset(&request, 0, sizeof(request));
    transport->downloadClient = VLAcquireClient(transport, transport->downloadPool ? transport->downloadPool : transport->uploadPool, transport->downloadPool != NULL);
    if (!transport->downloadClient) return 0;
    VLMuxClientSpend(transport->downloadClient);
    if (options->mode == VLXHTTPModeStreamOne) {
        if (transport->downloadPool) return 0;
        started = VLBuildXHTTPRequest(options, &request, options->uplinkMethod, NULL, NULL, 1, NULL, 0) &&
            (transport->downChannel = VLRequestPooled(transport->downloadClient, NULL, options, &request, 0)) != NULL;
        VLRequestFree(&request);
        return started;
    }
    started = VLBuildXHTTPRequest(download, &request, "GET", transport->sessionID, NULL, 0, NULL, 0) &&
        (transport->downChannel = VLRequestPooled(transport->downloadClient, NULL, download, &request, 1)) != NULL;
    VLRequestFree(&request);
    if (!started) return 0;
    if (transport->downloadPool) {
        transport->uploadClient = VLAcquireClient(transport, transport->uploadPool, 0);
        if (!transport->uploadClient) return 0;
    } else {
        transport->uploadClient = transport->downloadClient;
    }
    if (options->mode != VLXHTTPModeStreamUp) return 1;
    VLMuxClientSpend(transport->uploadClient);
    started = VLBuildXHTTPRequest(options, &request, options->uplinkMethod, transport->sessionID, NULL, 1, NULL, 0) &&
        (transport->upChannel = VLRequestPooled(transport->uploadClient, transport->downChannel, options, &request, 0)) != NULL;
    VLRequestFree(&request);
    return started;
}

static int VLStartXHTTP(VLHTTPTransport *transport)
{
    const VLTransportOptions *options = &transport->options;
    const VLTransportOptions *download = &transport->download;
    VLRequest request;
    int ok = 0;
    if (options->mode != VLXHTTPModeStreamOne) VLGenerateSessionID(transport);
    transport->maxEachPost = VLRangeRandom(options->maxEachPost);
    if (transport->maxEachPost <= 0) transport->maxEachPost = 1000000;
    VLHTTP1Reset(&transport->downReader);
    if (transport->pooled) return VLStartPooledXHTTP(transport);
    if (options->mode == VLXHTTPModeStreamOne) {
        if (transport->split) return 0;
        if (!VLBuildXHTTPRequest(options, &request, options->uplinkMethod, NULL, NULL, 1, NULL, 0)) goto done;
        if (options->http11) {
            ok = VLWriteH1Request(&transport->primary, &request, options->authority, "Transfer-Encoding: chunked\r\n", NULL, 0);
        } else {
            transport->h2 = OGCoreH2Create(&transport->primary, 0);
            ok = transport->h2 && (transport->downStream = VLRequestH2(transport->h2, options, &request, 0, 0, NULL)) > 0;
        }
        goto done;
    }
    if (!VLBuildXHTTPRequest(download, &request, "GET", transport->sessionID, NULL, 0, NULL, 0)) goto done;
    if (download->http11) {
        ok = VLWriteH1Request(&transport->primary, &request, download->authority, NULL, NULL, 0);
    } else {
        transport->h2 = OGCoreH2Create(&transport->primary, 0);
        ok = transport->h2 && (transport->downStream = VLRequestH2(transport->h2, download, &request, 1, 0, NULL)) > 0;
    }
    if (ok && transport->split && !options->http11)
        ok = (transport->uploadH2 = OGCoreH2Create(&transport->upload, 0)) != NULL;
    if (!ok || options->mode != VLXHTTPModeStreamUp) goto done;
    VLRequestFree(&request);
    ok = 0;
    if (!VLBuildXHTTPRequest(options, &request, options->uplinkMethod, transport->sessionID, NULL, 1, NULL, 0)) goto done;
    if (options->http11) {
        ok = VLOpenUpload(transport) && VLWriteH1Request(&transport->upload, &request, options->authority, "Transfer-Encoding: chunked\r\n", NULL, 0);
        transport->uploadHeadersSent = ok;
    } else {
        ok = (transport->upStream = VLRequestH2(VLUploadH2(transport), options, &request, 0, 1, NULL)) > 0;
    }
done:
    VLRequestFree(&request);
    return ok;
}

static void VLNormalizePath(VLTransportOptions *options)
{
    if (options->path[0] != '/') {
        size_t length = strnlen(options->path, sizeof(options->path) - 2);
        memmove(options->path + 1, options->path, length);
        options->path[0] = '/';
        options->path[length + 1] = 0;
    }
    if (options->kind == VLTransportKindXHTTP && (options->sessionPlacement == VLPlacementPath || options->seqPlacement == VLPlacementPath)) {
        size_t length = strlen(options->path);
        if (length + 1 < sizeof(options->path) && options->path[length - 1] != '/') {
            options->path[length] = '/';
            options->path[length + 1] = 0;
        }
    }
}

static VLHTTPTransport *VLTransportStart(VLHTTPTransport *transport)
{
    int started;
    VLNormalizePath(&transport->options);
    VLNormalizePath(&transport->download);
    started = transport->options.kind == VLTransportKindGRPC ? VLStartGRPC(transport) : VLStartXHTTP(transport);
    if (!started) {
        VLTransportDestroy(transport);
        return NULL;
    }
    return transport;
}

VLHTTPTransport *VLTransportCreate(const VLTransportOptions *options, const OGCoreStream *primary, VLTransportOpener opener, void *openerContext)
{
    VLHTTPTransport *transport = calloc(1, sizeof(*transport));
    if (!transport) return NULL;
    transport->options = *options;
    transport->download = *options;
    transport->primary = *primary;
    transport->opener = opener;
    transport->openerContext = openerContext;
    return VLTransportStart(transport);
}

VLHTTPTransport *VLTransportCreateSplit(const VLTransportOptions *uploadOptions, const VLTransportOptions *downloadOptions,
                                        const OGCoreStream *download, const OGCoreStream *upload, VLTransportOpener opener, void *openerContext)
{
    VLHTTPTransport *transport = calloc(1, sizeof(*transport));
    if (!transport) {
        if (upload->close) upload->close(upload->context);
        return NULL;
    }
    transport->options = *uploadOptions;
    transport->download = *downloadOptions;
    transport->download.kind = VLTransportKindXHTTP;
    transport->download.mode = uploadOptions->mode;
    transport->split = 1;
    transport->primary = *download;
    transport->upload = *upload;
    transport->uploadOpen = 1;
    VLHTTP1Reset(&transport->uploadReader);
    transport->opener = opener;
    transport->openerContext = openerContext;
    if (uploadOptions->kind != VLTransportKindXHTTP) {
        VLTransportDestroy(transport);
        return NULL;
    }
    return VLTransportStart(transport);
}

VLHTTPTransport *VLTransportCreatePooled(const VLTransportOptions *uploadOptions, const VLTransportOptions *downloadOptions,
                                         VLMuxPool *uploadPool, VLMuxPool *downloadPool,
                                         VLTransportDialer dialer, void *dialerContext, int *classic)
{
    VLHTTPTransport *transport = calloc(1, sizeof(*transport));
    int started;
    *classic = 0;
    if (!transport) {
        VLMuxPoolRelease(uploadPool);
        VLMuxPoolRelease(downloadPool);
        return NULL;
    }
    transport->options = *uploadOptions;
    transport->download = downloadOptions ? *downloadOptions : *uploadOptions;
    transport->download.kind = uploadOptions->kind;
    transport->download.mode = uploadOptions->mode;
    transport->options.http11 = transport->download.http11 = 0;
    transport->split = downloadPool != NULL;
    transport->pooled = 1;
    transport->uploadPool = uploadPool;
    transport->downloadPool = downloadPool;
    transport->dialer = dialer;
    transport->dialerContext = dialerContext;
    VLNormalizePath(&transport->options);
    VLNormalizePath(&transport->download);
    started = transport->options.kind == VLTransportKindGRPC ? VLStartGRPC(transport) : VLStartXHTTP(transport);
    if (started) return transport;
    *classic = transport->classic;
    transport->failed = 1;
    VLTransportDestroy(transport);
    return NULL;
}

int VLTransportDescriptor(VLHTTPTransport *transport)
{
    return transport->downChannel ? VLMuxDescriptor(transport->downChannel) : -1;
}

static int VLDrainUpload(VLHTTPTransport *transport, int block)
{
    uint8_t buffer[4096];
    while (transport->uploadOpen && (transport->uploadResponses > 0 || transport->options.mode == VLXHTTPModeStreamUp)) {
        int ready = transport->upload.pending && transport->upload.pending(transport->upload.context);
        ssize_t received;
        size_t offset = 0;
        if (!ready) {
            struct pollfd item;
            item.fd = transport->upload.descriptor ? transport->upload.descriptor(transport->upload.context) : -1;
            item.events = POLLIN;
            item.revents = 0;
            if (item.fd < 0) return 1;
            ready = poll(&item, 1, block ? 10000 : 0) > 0;
        }
        if (!ready) return !block;
        received = transport->upload.read(transport->upload.context, buffer, sizeof(buffer));
        if (received == OGCoreStreamAgain) continue;
        if (received <= 0) return 0;
        while (offset < (size_t)received) {
            int error = 0;
            offset += VLHTTP1Feed(&transport->uploadReader, buffer + offset, (size_t)received - offset, NULL, NULL, &error);
            if (error || (transport->uploadReader.status && transport->uploadReader.status != 200)) return 0;
            if (transport->uploadReader.state == VLHTTP1StateDone) {
                if (transport->uploadReader.status != 200) return 0;
                if (transport->uploadResponses > 0) transport->uploadResponses--;
                VLHTTP1Reset(&transport->uploadReader);
            }
        }
        if (block && transport->uploadResponses < VLUploadPipelineLimit / 2) return 1;
    }
    return 1;
}

static int VLWritePacket(VLHTTPTransport *transport, const uint8_t *bytes, size_t length)
{
    const VLTransportOptions *options = &transport->options;
    char sequence[24];
    VLRequest request;
    int dataInHeaders = options->dataPlacement == VLPlacementHeader || options->dataPlacement == VLPlacementCookie;
    int ok = 0;
    snprintf(sequence, sizeof(sequence), "%llu", (unsigned long long)transport->sequence++);
    if (!VLBuildXHTTPRequest(options, &request, options->uplinkMethod, transport->sessionID, sequence, 0,
                             dataInHeaders ? bytes : NULL, dataInHeaders ? length : 0)) {
        VLRequestFree(&request);
        return 0;
    }
    if (dataInHeaders) VLRequestAdd(&request, "cache-control", "no-store");
    if (transport->pooled) {
        OGCoreH2Header headers[VLRequestHeaderLimit + 5];
        char contentLength[24];
        size_t count;
        if (!VLMuxClientSpend(transport->uploadClient)) {
            VLMuxClient *fresh = VLAcquireClient(transport, transport->uploadPool, 0);
            if (fresh) {
                if (transport->uploadClient != transport->downloadClient) VLMuxClientRelease(transport->uploadClient);
                transport->uploadClient = fresh;
            }
        }
        snprintf(contentLength, sizeof(contentLength), "%zu", dataInHeaders ? (size_t)0 : length);
        count = VLRequestFields(options, &request, contentLength, headers);
        ok = !request.failed && VLMuxPost(transport->uploadClient, transport->downChannel, headers, count, bytes, dataInHeaders ? 0 : length);
    } else if (!options->http11) {
        char contentLength[24];
        int32_t streamID;
        snprintf(contentLength, sizeof(contentLength), "%zu", dataInHeaders ? (size_t)0 : length);
        streamID = VLRequestH2(VLUploadH2(transport), options, &request, dataInHeaders || !length, 1, contentLength);
        ok = streamID > 0 && (dataInHeaders || !length || OGCoreH2Send(VLUploadH2(transport), streamID, bytes, length, 1));
        if (ok) VLPumpUploadH2(transport);
        if (transport->failed) ok = 0;
    } else {
        char framing[48];
        snprintf(framing, sizeof(framing), "Content-Length: %zu\r\n", dataInHeaders ? (size_t)0 : length);
        for (int attempt = 0; attempt < 2 && !ok; attempt++) {
            int fresh = !transport->uploadOpen;
            if (!VLOpenUpload(transport)) break;
            if (transport->uploadResponses >= VLUploadPipelineLimit && !VLDrainUpload(transport, 1)) {
                VLCloseUpload(transport);
                continue;
            }
            ok = VLWriteH1Request(&transport->upload, &request, options->authority, framing, dataInHeaders ? NULL : bytes, dataInHeaders ? 0 : length);
            if (ok) {
                transport->uploadResponses++;
                ok = VLDrainUpload(transport, 0);
                if (!ok) VLCloseUpload(transport);
            } else {
                VLCloseUpload(transport);
                if (fresh) break;
            }
        }
    }
    VLRequestFree(&request);
    return ok;
}

static int64_t VLPostDueIn(VLHTTPTransport *transport)
{
    uint64_t now = VLNowMillis();
    if (!transport->lastPost || now >= transport->lastPost + (uint64_t)transport->postInterval) return 0;
    return (int64_t)(transport->lastPost + (uint64_t)transport->postInterval - now);
}

static int VLAppendPending(VLHTTPTransport *transport, const uint8_t *bytes, size_t length)
{
    if (transport->pendingLength + length > transport->pendingCapacity) {
        size_t capacity = transport->pendingCapacity ? transport->pendingCapacity : 16384;
        uint8_t *grown;
        while (capacity < transport->pendingLength + length) capacity *= 2;
        if (capacity > VLPendingPostLimit) capacity = VLPendingPostLimit;
        if (capacity < transport->pendingLength + length) return 0;
        grown = realloc(transport->pending, capacity);
        if (!grown) return 0;
        transport->pending = grown;
        transport->pendingCapacity = capacity;
    }
    memcpy(transport->pending + transport->pendingLength, bytes, length);
    transport->pendingLength += length;
    return 1;
}

static int VLPostPending(VLHTTPTransport *transport)
{
    size_t chunk = transport->pendingLength < (size_t)transport->maxEachPost ? transport->pendingLength : (size_t)transport->maxEachPost;
    if (!chunk) return 1;
    if (!VLWritePacket(transport, transport->pending, chunk)) {
        transport->failed = 1;
        return 0;
    }
    memmove(transport->pending, transport->pending + chunk, transport->pendingLength - chunk);
    transport->pendingLength -= chunk;
    transport->lastPost = VLNowMillis();
    transport->postInterval = VLRangeRandom(transport->options.minPostsInterval);
    return 1;
}

static int VLWriteChunked(OGCoreStream *stream, const uint8_t *bytes, size_t length)
{
    char header[24];
    size_t headerLength = (size_t)snprintf(header, sizeof(header), "%zx\r\n", length);
    uint8_t *frame = malloc(headerLength + length + 2);
    int written;
    if (!frame) return 0;
    memcpy(frame, header, headerLength);
    memcpy(frame + headerLength, bytes, length);
    memcpy(frame + headerLength + length, "\r\n", 2);
    written = stream->write(stream->context, frame, headerLength + length + 2);
    free(frame);
    return written;
}

int VLTransportWrite(VLHTTPTransport *transport, const uint8_t *bytes, size_t length)
{
    const VLTransportOptions *options = &transport->options;
    size_t offset = 0;
    if (transport->failed) return 0;
    if (!length) return 1;
    if (options->kind == VLTransportKindGRPC) {
        while (offset < length) {
            size_t chunk = length - offset > VLGRPCWriteChunk ? VLGRPCWriteChunk : length - offset;
            uint8_t header[16];
            size_t headerLength = 6;
            size_t value = chunk;
            uint8_t *frame;
            int written;
            header[5] = 0x0a;
            while (value >= 128) {
                header[headerLength++] = (uint8_t)((value & 127) | 128);
                value >>= 7;
            }
            header[headerLength++] = (uint8_t)value;
            header[0] = 0;
            header[1] = (uint8_t)((headerLength - 5 + chunk) >> 24);
            header[2] = (uint8_t)((headerLength - 5 + chunk) >> 16);
            header[3] = (uint8_t)((headerLength - 5 + chunk) >> 8);
            header[4] = (uint8_t)(headerLength - 5 + chunk);
            frame = malloc(headerLength + chunk);
            if (!frame) return 0;
            memcpy(frame, header, headerLength);
            memcpy(frame + headerLength, bytes + offset, chunk);
            written = transport->pooled ? VLMuxSend(transport->downChannel, frame, headerLength + chunk, 0)
                                        : OGCoreH2Send(transport->h2, transport->downStream, frame, headerLength + chunk, 0);
            free(frame);
            if (!written) {
                transport->failed = 1;
                return 0;
            }
            offset += chunk;
        }
        return 1;
    }
    if (options->mode == VLXHTTPModeStreamOne) {
        int written = transport->pooled ? VLMuxSend(transport->downChannel, bytes, length, 0)
            : options->http11 ? VLWriteChunked(&transport->primary, bytes, length)
                              : OGCoreH2Send(transport->h2, transport->downStream, bytes, length, 0);
        if (!written) transport->failed = 1;
        return written;
    }
    if (options->mode == VLXHTTPModeStreamUp) {
        int written = transport->pooled ? VLMuxSend(transport->upChannel, bytes, length, 0)
            : options->http11 ? (transport->uploadOpen && VLWriteChunked(&transport->upload, bytes, length) && VLDrainUpload(transport, 0))
                              : OGCoreH2Send(VLUploadH2(transport), transport->upStream, bytes, length, 0);
        if (written && !options->http11 && !transport->pooled) {
            VLPumpUploadH2(transport);
            written = !transport->failed;
        }
        if (!written) transport->failed = 1;
        return written;
    }
    if (options->minPostsInterval.to <= 0) {
        while (offset < length) {
            size_t chunk = length - offset > (size_t)transport->maxEachPost ? (size_t)transport->maxEachPost : length - offset;
            if (!VLWritePacket(transport, bytes + offset, chunk)) {
                transport->failed = 1;
                return 0;
            }
            offset += chunk;
        }
        return 1;
    }
    while (offset < length) {
        size_t room = VLPendingPostLimit - transport->pendingLength;
        size_t chunk;
        if (!room) {
            int64_t wait = VLPostDueIn(transport);
            if (wait > 0) usleep((useconds_t)(wait * 1000));
            if (!VLPostPending(transport)) return 0;
            continue;
        }
        chunk = length - offset < room ? length - offset : room;
        if (!VLAppendPending(transport, bytes + offset, chunk)) {
            transport->failed = 1;
            return 0;
        }
        offset += chunk;
    }
    if (VLPostDueIn(transport) == 0) return VLPostPending(transport);
    return 1;
}

static int64_t VLKeepAliveDueIn(VLHTTPTransport *transport, OGCoreH2Connection *connection)
{
    int64_t age, interval;
    uint64_t idle;
    if (!connection || transport->options.keepAlive <= 0) return -1;
    interval = (int64_t)transport->options.keepAlive * 1000;
    age = OGCoreH2PingAgeMillis(connection);
    if (age >= 0) {
        int64_t limit = (int64_t)(transport->options.pingTimeout > 0 ? transport->options.pingTimeout : 15) * 1000;
        return age >= limit ? 0 : limit - age;
    }
    idle = OGCoreH2IdleMillis(connection);
    return (int64_t)idle >= interval ? 0 : interval - (int64_t)idle;
}

static int VLKeepAlive(VLHTTPTransport *transport, OGCoreH2Connection *connection)
{
    int64_t age;
    if (!connection || transport->options.keepAlive <= 0) return 1;
    age = OGCoreH2PingAgeMillis(connection);
    if (age >= 0) return age < (int64_t)(transport->options.pingTimeout > 0 ? transport->options.pingTimeout : 15) * 1000;
    if (OGCoreH2IdleMillis(connection) >= (uint64_t)transport->options.keepAlive * 1000) return OGCoreH2SendPing(connection);
    return 1;
}

int VLTransportTimerMillis(VLHTTPTransport *transport)
{
    int64_t best = -1, value;
    if (!transport || transport->failed) return -1;
    if (transport->pendingLength) best = VLPostDueIn(transport);
    value = VLKeepAliveDueIn(transport, transport->h2);
    if (value >= 0 && (best < 0 || value < best)) best = value;
    value = VLKeepAliveDueIn(transport, transport->uploadH2);
    if (value >= 0 && (best < 0 || value < best)) best = value;
    return best > 2000000000 ? 2000000000 : (int)best;
}

void VLTransportStartRelay(VLHTTPTransport *transport)
{
    if (transport && transport->downChannel) VLMuxStartRelay(transport->downChannel);
}

int VLTransportTick(VLHTTPTransport *transport)
{
    if (!transport || transport->failed) return 0;
    if (transport->pendingLength && VLPostDueIn(transport) == 0 && !VLPostPending(transport)) return 0;
    if (transport->uploadH2) VLPumpUploadH2(transport);
    if (transport->failed) return 0;
    if (!VLKeepAlive(transport, transport->h2) || !VLKeepAlive(transport, transport->uploadH2)) {
        transport->failed = 1;
        return 0;
    }
    return 1;
}

static ssize_t VLTakeOutput(VLHTTPTransport *transport, uint8_t *bytes, size_t capacity)
{
    size_t available = transport->outputEnd - transport->outputStart;
    size_t count = available < capacity ? available : capacity;
    memcpy(bytes, transport->output + transport->outputStart, count);
    transport->outputStart += count;
    return (ssize_t)count;
}

static ssize_t VLReadH2(VLHTTPTransport *transport, uint8_t *bytes, size_t capacity)
{
    uint8_t buffer[VLReadChunk];
    int pumped = 0;
    for (;;) {
        ssize_t received;
        int status = transport->pooled ? VLMuxStatus(transport->downChannel) : OGCoreH2Status(transport->h2, transport->downStream);
        if (status && status != 200) return -1;
        received = transport->pooled ? VLMuxReceive(transport->downChannel, buffer, sizeof(buffer))
                                     : OGCoreH2Receive(transport->h2, transport->downStream, buffer, sizeof(buffer));
        if (received > 0) {
            if (transport->options.kind == VLTransportKindGRPC) {
                if (!VLGRPCConsume(transport, buffer, (size_t)received)) return -1;
                if (transport->outputEnd > transport->outputStart) return VLTakeOutput(transport, bytes, capacity);
                continue;
            }
            if (!VLOutputAppend(transport, buffer, (size_t)received)) return -1;
            return VLTakeOutput(transport, bytes, capacity);
        }
        if (received == 0) {
            if (transport->options.kind == VLTransportKindGRPC) {
                int grpcStatus = transport->pooled ? VLMuxGRPCStatus(transport->downChannel) : OGCoreH2GRPCStatus(transport->h2, transport->downStream);
                return grpcStatus <= 0 ? 0 : -1;
            }
            return 0;
        }
        if (received == -1) return -1;
        if (pumped || transport->pooled) return OGCoreStreamAgain;
        pumped = 1;
        received = OGCoreH2Pump(transport->h2);
        if (received == 0 || received == -1) return received;
        if (received == OGCoreStreamAgain) return OGCoreStreamAgain;
    }
}

static ssize_t VLReadH1(VLHTTPTransport *transport, uint8_t *bytes, size_t capacity)
{
    uint8_t buffer[VLReadChunk];
    ssize_t received;
    size_t offset = 0;
    if (transport->downloadEnded) return 0;
    received = transport->primary.read(transport->primary.context, buffer, sizeof(buffer));
    if (received == OGCoreStreamAgain) return OGCoreStreamAgain;
    if (received <= 0) {
        if (received == 0 && transport->downReader.state == VLHTTP1StateUntilClose) return 0;
        return received == 0 ? 0 : -1;
    }
    while (offset < (size_t)received) {
        int error = 0;
        offset += VLHTTP1Feed(&transport->downReader, buffer + offset, (size_t)received - offset, VLOutputAppend, transport, &error);
        if (error) return -1;
        if (transport->downReader.status && transport->downReader.status != 200) return -1;
        if (transport->downReader.state == VLHTTP1StateDone) {
            transport->downloadEnded = 1;
            break;
        }
    }
    if (transport->outputEnd > transport->outputStart) return VLTakeOutput(transport, bytes, capacity);
    return transport->downloadEnded ? 0 : OGCoreStreamAgain;
}

ssize_t VLTransportRead(VLHTTPTransport *transport, uint8_t *bytes, size_t capacity)
{
    ssize_t result;
    if (transport->outputEnd > transport->outputStart) return VLTakeOutput(transport, bytes, capacity);
    if (transport->failed) return -1;
    result = transport->h2 || transport->pooled ? VLReadH2(transport, bytes, capacity) : VLReadH1(transport, bytes, capacity);
    if (result == -1) transport->failed = 1;
    if (transport->uploadH2) {
        VLPumpUploadH2(transport);
        if (transport->failed) return -1;
    } else if (transport->uploadOpen && !VLDrainUpload(transport, 0)) {
        transport->failed = 1;
        return -1;
    }
    return result;
}

int VLTransportPending(VLHTTPTransport *transport)
{
    if (transport->outputEnd > transport->outputStart) return 1;
    if (transport->pooled) return 0;
    if (transport->h2) return OGCoreH2Buffered(transport->h2, transport->downStream) || OGCoreH2Pending(transport->h2);
    return transport->primary.pending && transport->primary.pending(transport->primary.context);
}

void VLTransportDestroy(VLHTTPTransport *transport)
{
    if (!transport) return;
    while (transport->pendingLength && !transport->failed && VLPostPending(transport)) {}
    VLMuxClose(transport->upChannel);
    VLMuxClose(transport->downChannel);
    if (transport->uploadClient != transport->downloadClient) VLMuxClientRelease(transport->uploadClient);
    VLMuxClientRelease(transport->downloadClient);
    VLMuxPoolRelease(transport->uploadPool);
    VLMuxPoolRelease(transport->downloadPool);
    OGCoreH2Destroy(transport->h2);
    OGCoreH2Destroy(transport->uploadH2);
    VLCloseUpload(transport);
    free(transport->pending);
    free(transport->message);
    free(transport->output);
    free(transport);
}
