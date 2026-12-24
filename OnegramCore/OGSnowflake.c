#ifndef ONEGRAM_ARMV6
#include "OGSnowflake.h"
#include "OGCoreSocket.h"
#include "OGCoreSupport.h"
#include "OGMeek.h"
#include "OGTurbo.h"
#include "VLESSEncoding.h"
#include "../thirdparty/TgVoipWebrtcIOS6/src/tgcalls/Ios6DataChannel.h"
#include <arpa/inet.h>
#include <errno.h>
#include <netinet/in.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>
#include <openssl/evp.h>
#include <openssl/hmac.h>

#ifdef MSG_NOSIGNAL
#define OG_SNOWFLAKE_SEND_FLAGS (MSG_DONTWAIT | MSG_NOSIGNAL)
#else
#define OG_SNOWFLAKE_SEND_FLAGS MSG_DONTWAIT
#endif

enum {
    OGSnowflakeMTU = 1400,
    OGSnowflakeWindow = 1024,
    OGSnowflakeStunLimit = 12,
    OGSnowflakeFrontLimit = 8,
    OGSnowflakeGatherMilliseconds = 3000,
    OGSnowflakeOpenMilliseconds = 10000,
    OGSnowflakeStaleMilliseconds = 20000,
    OGSnowflakeRetryMilliseconds = 1000,
    OGSnowflakeDialAttempts = 8,
    OGSnowflakeTextLimit = 32768,
    OGSnowflakeQueueAttempts = 5,
    OGSnowflakeResponseLimit = 100000,
    OGSnowflakeOutputLimit = 262144,
    OGSnowflakeInputLimit = 65536
};

static const uint8_t OGSnowflakeToken[8] = {0x12, 0x93, 0x60, 0x5d, 0x27, 0x81, 0x75, 0xf5};

typedef enum {
    OGSnowflakeRendezvousHTTP,
    OGSnowflakeRendezvousAMP,
    OGSnowflakeRendezvousSQS
} OGSnowflakeRendezvousKind;

typedef struct {
    const OGSnowflakeTarget *target;
    OGSnowflakeRendezvousKind kind;
    char host[256];
    char path[512];
    char base[512];
    uint16_t port;
    char ampHost[320];
    char ampPath[512];
    uint16_t ampPort;
    char sqsHost[256];
    char sqsPath[512];
    char sqsRegion[64];
    char sqsKey[128];
    char sqsSecret[128];
    char fronts[OGSnowflakeFrontLimit][256];
    int frontCount;
    struct sockaddr_storage stun[OGSnowflakeStunLimit];
    int stunCount;
    int unrestricted;
    TGIOS6DataChannel *channel;
    int peer;
    OGTurbo *turbo;
    uint8_t clientID[8];
    uint8_t *output;
    size_t outputStart;
    size_t outputEnd;
    uint8_t *input;
    size_t inputLength;
} OGSnowflakeSession;

static int OGSnowflakeCancelled(const OGSnowflakeSession *session)
{
    return session->target->cancelled && session->target->cancelled(session->target->context);
}

static size_t OGSnowflakeEscape(const char *text, char *out, size_t capacity)
{
    static const char digits[] = "0123456789abcdef";
    size_t length = 0;
    for (const unsigned char *cursor = (const unsigned char *)text; *cursor; ++cursor) {
        char escaped[7];
        size_t size = 0;
        unsigned char c = *cursor;
        if (c == '"' || c == '\\') {
            escaped[size++] = '\\';
            escaped[size++] = (char)c;
        } else if (c == '\n') {
            escaped[size++] = '\\';
            escaped[size++] = 'n';
        } else if (c == '\r') {
            escaped[size++] = '\\';
            escaped[size++] = 'r';
        } else if (c < 0x20) {
            memcpy(escaped, "\\u00", 4);
            escaped[4] = digits[c >> 4];
            escaped[5] = digits[c & 15];
            size = 6;
        } else {
            escaped[size++] = (char)c;
        }
        if (capacity - length <= size) return 0;
        memcpy(out + length, escaped, size);
        length += size;
    }
    out[length] = 0;
    return length;
}

static int OGSnowflakeHex(const char *text, unsigned *value)
{
    *value = 0;
    for (int i = 0; i < 4; ++i) {
        char c = text[i];
        unsigned digit;
        if (c >= '0' && c <= '9') digit = (unsigned)(c - '0');
        else if (c >= 'a' && c <= 'f') digit = (unsigned)(c - 'a' + 10);
        else if (c >= 'A' && c <= 'F') digit = (unsigned)(c - 'A' + 10);
        else return 0;
        *value = (*value << 4) | digit;
    }
    return 1;
}

static int OGSnowflakeUTF8(unsigned code, char *out, size_t capacity, size_t *length)
{
    char bytes[4];
    size_t size;
    if (code < 0x80) {
        bytes[0] = (char)code;
        size = 1;
    } else if (code < 0x800) {
        bytes[0] = (char)(0xC0 | (code >> 6));
        bytes[1] = (char)(0x80 | (code & 0x3F));
        size = 2;
    } else if (code < 0x10000) {
        bytes[0] = (char)(0xE0 | (code >> 12));
        bytes[1] = (char)(0x80 | ((code >> 6) & 0x3F));
        bytes[2] = (char)(0x80 | (code & 0x3F));
        size = 3;
    } else {
        bytes[0] = (char)(0xF0 | (code >> 18));
        bytes[1] = (char)(0x80 | ((code >> 12) & 0x3F));
        bytes[2] = (char)(0x80 | ((code >> 6) & 0x3F));
        bytes[3] = (char)(0x80 | (code & 0x3F));
        size = 4;
    }
    if (capacity - *length <= size) return 0;
    memcpy(out + *length, bytes, size);
    *length += size;
    return 1;
}

static int OGSnowflakeString(const char *json, const char *key, char *out, size_t capacity)
{
    char quoted[64];
    int quotedLength = snprintf(quoted, sizeof(quoted), "\"%s\"", key);
    if (quotedLength <= 0 || (size_t)quotedLength >= sizeof(quoted)) return 0;
    const char *cursor = json;
    while ((cursor = strstr(cursor, quoted))) {
        const char *value = cursor + quotedLength;
        while (*value == ' ' || *value == '\t' || *value == '\r' || *value == '\n') ++value;
        if (*value != ':') {
            cursor += quotedLength;
            continue;
        }
        ++value;
        while (*value == ' ' || *value == '\t' || *value == '\r' || *value == '\n') ++value;
        if (*value != '"') return 0;
        ++value;
        size_t length = 0;
        while (*value && *value != '"') {
            if (*value != '\\') {
                if (capacity - length <= 1) return 0;
                out[length++] = *value++;
                continue;
            }
            ++value;
            char c = *value++;
            unsigned code = 0;
            switch (c) {
                case '"': case '\\': case '/': code = (unsigned char)c; break;
                case 'b': code = '\b'; break;
                case 'f': code = '\f'; break;
                case 'n': code = '\n'; break;
                case 'r': code = '\r'; break;
                case 't': code = '\t'; break;
                case 'u': {
                    if (!OGSnowflakeHex(value, &code)) return 0;
                    value += 4;
                    if (code >= 0xD800 && code < 0xDC00) {
                        unsigned low;
                        if (value[0] != '\\' || value[1] != 'u' || !OGSnowflakeHex(value + 2, &low) || low < 0xDC00 || low > 0xDFFF) return 0;
                        value += 6;
                        code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00);
                    }
                    break;
                }
                default: return 0;
            }
            if (!OGSnowflakeUTF8(code, out, capacity, &length)) return 0;
        }
        if (*value != '"') return 0;
        out[length] = 0;
        return 1;
    }
    return 0;
}

static int OGSnowflakeCopy(char *out, size_t capacity, const char *begin, size_t length)
{
    if (!length || length >= capacity) return 0;
    memcpy(out, begin, length);
    out[length] = 0;
    return 1;
}

static int OGSnowflakeParseBroker(OGSnowflakeSession *session, const char *url)
{
    static const char scheme[] = "https://";
    if (!url || strncasecmp(url, scheme, sizeof(scheme) - 1)) return 0;
    const char *host = url + sizeof(scheme) - 1;
    const char *slash = strchr(host, '/');
    size_t authority = slash ? (size_t)(slash - host) : strlen(host);
    const char *colon = memchr(host, ':', authority);
    session->port = 443;
    if (colon) {
        long port = strtol(colon + 1, NULL, 10);
        if (port <= 0 || port > 65535) return 0;
        session->port = (uint16_t)port;
    }
    if (!OGSnowflakeCopy(session->host, sizeof(session->host), host, colon ? (size_t)(colon - host) : authority)) return 0;
    const char *path = slash ? slash : "/";
    const char *last = strrchr(path, '/');
    size_t prefix = (size_t)(last - path) + 1;
    if (prefix + sizeof("client") > sizeof(session->path)) return 0;
    memcpy(session->path, path, prefix);
    memcpy(session->base, path, prefix);
    session->base[prefix] = 0;
    memcpy(session->path + prefix, "client", sizeof("client"));
    return 1;
}

static int OGSnowflakeSplitURL(const char *url, char *host, size_t hostCapacity, char *path, size_t pathCapacity, uint16_t *port)
{
    static const char scheme[] = "https://";
    if (!url || strncasecmp(url, scheme, sizeof(scheme) - 1)) return 0;
    const char *authority = url + sizeof(scheme) - 1;
    const char *slash = strchr(authority, '/');
    size_t length = slash ? (size_t)(slash - authority) : strlen(authority);
    const char *colon = memchr(authority, ':', length);
    *port = 443;
    if (colon) {
        long value = strtol(colon + 1, NULL, 10);
        if (value <= 0 || value > 65535) return 0;
        *port = (uint16_t)value;
    }
    if (!OGSnowflakeCopy(host, hostCapacity, authority, colon ? (size_t)(colon - authority) : length)) return 0;
    const char *rest = slash ? slash : "/";
    if (strlen(rest) >= pathCapacity) return 0;
    strcpy(path, rest);
    return 1;
}

static void OGSnowflakeHexBytes(const uint8_t *bytes, size_t length, char *out)
{
    static const char digits[] = "0123456789abcdef";
    for (size_t i = 0; i < length; ++i) {
        out[i * 2] = digits[bytes[i] >> 4];
        out[i * 2 + 1] = digits[bytes[i] & 15];
    }
    out[length * 2] = 0;
}

static size_t OGSnowflakeBase64URL(const uint8_t *bytes, size_t length, char *out, size_t capacity)
{
    static const char alphabet[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
    size_t written = 0;
    uint32_t buffer = 0;
    int bits = 0;
    for (size_t i = 0; i < length; ++i) {
        buffer = (buffer << 8) | bytes[i];
        bits += 8;
        while (bits >= 6) {
            if (written + 1 >= capacity) return 0;
            out[written++] = alphabet[(buffer >> (bits - 6)) & 63];
            bits -= 6;
        }
    }
    if (bits > 0) {
        if (written + 1 >= capacity) return 0;
        out[written++] = alphabet[(buffer << (6 - bits)) & 63];
    }
    out[written] = 0;
    return written;
}

static int OGSnowflakeParseAMP(OGSnowflakeSession *session, const char *cache)
{
    char cacheHost[256], cachePath[512];
    if (!OGSnowflakeSplitURL(cache, cacheHost, sizeof(cacheHost), cachePath, sizeof(cachePath), &session->ampPort)) return 0;
    char prefix[600];
    size_t length = 0;
    for (const char *c = session->host; *c && length + 8 < sizeof(prefix); ++c) {
        char lower = (*c >= 'A' && *c <= 'Z') ? (char)(*c + 32) : *c;
        if (lower == '-') {
            prefix[length++] = '-';
            prefix[length++] = '-';
        } else {
            prefix[length++] = lower == '.' ? '-' : lower;
        }
    }
    prefix[length] = 0;
    if (length >= 4 && prefix[2] == '-' && prefix[3] == '-') {
        memmove(prefix + 2, prefix, length);
        prefix[0] = '0';
        prefix[1] = '-';
        prefix[length + 2] = '-';
        prefix[length + 3] = '0';
        length += 4;
        prefix[length] = 0;
    }
    if (length > 63) {
        static const char alphabet[] = "abcdefghijklmnopqrstuvwxyz234567";
        uint8_t digest[32];
        unsigned digestLength = 0;
        if (!EVP_Digest(session->host, strlen(session->host), digest, &digestLength, EVP_sha256(), NULL)) return 0;
        uint32_t buffer = 0;
        int bits = 0;
        length = 0;
        for (unsigned i = 0; i < digestLength; ++i) {
            buffer = (buffer << 8) | digest[i];
            bits += 8;
            while (bits >= 5) {
                prefix[length++] = alphabet[(buffer >> (bits - 5)) & 31];
                bits -= 5;
            }
        }
        if (bits > 0) prefix[length++] = alphabet[(buffer << (5 - bits)) & 31];
        prefix[length] = 0;
    }
    int size = snprintf(session->ampHost, sizeof(session->ampHost), "%s.%s", prefix, cacheHost);
    if (size <= 0 || (size_t)size >= sizeof(session->ampHost)) return 0;
    size_t cacheLength = strlen(cachePath);
    while (cacheLength && cachePath[cacheLength - 1] == '/') cachePath[--cacheLength] = 0;
    size = snprintf(session->ampPath, sizeof(session->ampPath), "%s/c/s/%s%samp/client/", cachePath, session->host, session->base);
    return size > 0 && (size_t)size < sizeof(session->ampPath);
}

static int OGSnowflakeParseSQS(OGSnowflakeSession *session, const char *queue, const char *credentials)
{
    uint16_t port;
    if (!credentials || !OGSnowflakeSplitURL(queue, session->sqsHost, sizeof(session->sqsHost), session->sqsPath,
                                             sizeof(session->sqsPath), &port) || port != 443) return 0;
    const char *suffix = ".amazonaws.com";
    size_t hostLength = strlen(session->sqsHost), suffixLength = strlen(suffix);
    if (strncasecmp(session->sqsHost, "sqs.", 4) || hostLength <= 4 + suffixLength ||
        strcasecmp(session->sqsHost + hostLength - suffixLength, suffix) ||
        !OGSnowflakeCopy(session->sqsRegion, sizeof(session->sqsRegion), session->sqsHost + 4, hostLength - 4 - suffixLength))
        return 0;
    uint8_t decoded[1024];
    size_t decodedLength = 0;
    if (!VLDecodeBase64Bytes(credentials, strlen(credentials), decoded, sizeof(decoded) - 1, &decodedLength)) return 0;
    decoded[decodedLength] = 0;
    return OGSnowflakeString((const char *)decoded, "aws-access-key-id", session->sqsKey, sizeof(session->sqsKey)) &&
        OGSnowflakeString((const char *)decoded, "aws-secret-key", session->sqsSecret, sizeof(session->sqsSecret));
}

static void OGSnowflakeParseFronts(OGSnowflakeSession *session, const char *fronts)
{
    const char *cursor = fronts;
    while (cursor && *cursor && session->frontCount < OGSnowflakeFrontLimit) {
        const char *comma = strchr(cursor, ',');
        size_t length = comma ? (size_t)(comma - cursor) : strlen(cursor);
        if (OGSnowflakeCopy(session->fronts[session->frontCount], sizeof(session->fronts[0]), cursor, length)) ++session->frontCount;
        cursor = comma ? comma + 1 : NULL;
    }
}

static void OGSnowflakeResolveStun(OGSnowflakeSession *session, const char *ice)
{
    char servers[16][256];
    int count = 0;
    const char *cursor = ice;
    while (cursor && *cursor && count < 16) {
        const char *comma = strchr(cursor, ',');
        size_t length = comma ? (size_t)(comma - cursor) : strlen(cursor);
        if (length > 5 && !strncasecmp(cursor, "stun:", 5) && OGSnowflakeCopy(servers[count], sizeof(servers[0]), cursor + 5, length - 5))
            ++count;
        cursor = comma ? comma + 1 : NULL;
    }
    for (int i = count - 1; i > 0; --i) {
        int j = (int)OGCoreRandomUniform((uint32_t)i + 1);
        char swap[256];
        memcpy(swap, servers[i], sizeof(swap));
        memcpy(servers[i], servers[j], sizeof(swap));
        memcpy(servers[j], swap, sizeof(swap));
    }
    if (count > 2) count = (count + 1) / 2;
    for (int i = 0; i < count && session->stunCount < OGSnowflakeStunLimit && !OGSnowflakeCancelled(session); ++i) {
        char *name = servers[i];
        unsigned short port = 3478;
        char *colon = strrchr(name, ':');
        if (colon) {
            long value = strtol(colon + 1, NULL, 10);
            if (value <= 0 || value > 65535) continue;
            port = (unsigned short)value;
            *colon = 0;
        }
        OGCoreSocketAddress addresses[OGCoreSocketAddressLimit];
        OGCoreConnectFailure failure;
        int resolved = OGCoreSocketResolve(name, port, 3.0, addresses, OGCoreSocketAddressLimit, &failure);
        int families = 0;
        for (int k = 0; k < resolved && session->stunCount < OGSnowflakeStunLimit; ++k) {
            int family = addresses[k].storage.ss_family;
            int bit = family == AF_INET ? 1 : family == AF_INET6 ? 2 : 0;
            if (!bit || (families & bit)) continue;
            families |= bit;
            memset(&session->stun[session->stunCount], 0, sizeof(session->stun[0]));
            memcpy(&session->stun[session->stunCount++], &addresses[k].storage, addresses[k].length);
        }
    }
}

static void OGSnowflakeDisconnect(OGSnowflakeSession *session)
{
    TGIOS6DataChannelDestroy(session->channel);
    session->channel = NULL;
    session->peer = -1;
    session->outputStart = session->outputEnd = 0;
    session->inputLength = 0;
}

static int OGSnowflakeQueue(OGSnowflakeSession *session, const uint8_t *bytes, size_t length)
{
    if (session->outputStart == session->outputEnd) session->outputStart = session->outputEnd = 0;
    if (OGSnowflakeOutputLimit - session->outputEnd < length && session->outputStart) {
        memmove(session->output, session->output + session->outputStart, session->outputEnd - session->outputStart);
        session->outputEnd -= session->outputStart;
        session->outputStart = 0;
    }
    if (OGSnowflakeOutputLimit - session->outputEnd < length) return 0;
    memcpy(session->output + session->outputEnd, bytes, length);
    session->outputEnd += length;
    return 1;
}

static void OGSnowflakeOutput(const uint8_t *packet, size_t length, void *context)
{
    OGSnowflakeSession *session = context;
    uint8_t prefix[3];
    size_t size;
    if (session->peer < 0) return;
    if (length < 64) {
        prefix[0] = (uint8_t)(0x80 | length);
        size = 1;
    } else if (length < 8192) {
        prefix[0] = (uint8_t)(0xC0 | ((length >> 7) & 0x3F));
        prefix[1] = (uint8_t)(length & 0x7F);
        size = 2;
    } else if (length < 1048576) {
        prefix[0] = (uint8_t)(0xC0 | ((length >> 14) & 0x3F));
        prefix[1] = (uint8_t)(0x80 | ((length >> 7) & 0x7F));
        prefix[2] = (uint8_t)(length & 0x7F);
        size = 3;
    } else {
        return;
    }
    if (OGSnowflakeOutputLimit - (session->outputEnd - session->outputStart) < size + length) return;
    OGSnowflakeQueue(session, prefix, size);
    OGSnowflakeQueue(session, packet, length);
}

static int OGSnowflakeFlush(OGSnowflakeSession *session)
{
    while (session->outputStart < session->outputEnd) {
        ssize_t sent = send(session->peer, session->output + session->outputStart, session->outputEnd - session->outputStart,
                            OG_SNOWFLAKE_SEND_FLAGS);
        if (sent < 0 && errno == EINTR) continue;
        if (sent < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) return 1;
        if (sent <= 0) return 0;
        session->outputStart += (size_t)sent;
    }
    return 1;
}

static int OGSnowflakeDecode(OGSnowflakeSession *session)
{
    size_t position = 0;
    while (position < session->inputLength) {
        const uint8_t *frame = session->input + position;
        size_t available = session->inputLength - position;
        size_t header = 1;
        size_t length = frame[0] & 0x3F;
        int more = (frame[0] & 0x40) != 0;
        while (more) {
            if (header == 3) return 0;
            if (header >= available) goto incomplete;
            more = (frame[header] & 0x80) != 0;
            length = (length << 7) | (frame[header] & 0x7F);
            ++header;
        }
        if (header + length > OGSnowflakeInputLimit) return 0;
        if (header + length > available) goto incomplete;
        if (frame[0] & 0x80) OGTurboInput(session->turbo, frame + header, length);
        position += header + length;
    }
incomplete:
    if (position) {
        memmove(session->input, session->input + position, session->inputLength - position);
        session->inputLength -= position;
    }
    return 1;
}

static void OGSnowflakeWait(const OGSnowflakeSession *session, int milliseconds);

static int OGSnowflakeExchangeHTTP(OGSnowflakeSession *session, const char *body, size_t size, uint8_t *response, size_t *length)
{
    const OGSnowflakeTarget *target = session->target;
    const char *front = session->frontCount ? session->fronts[OGCoreRandomUniform((uint32_t)session->frontCount)] : session->host;
    OGMeekTarget meek = {session->host, session->path, front, session->port, target->trust, target->cancelled, target->context};
    OGMeekClient *client = OGMeekClientCreate(&meek);
    int result = client && OGMeekClientPost(client, "", (const uint8_t *)body, size, response, OGSnowflakeResponseLimit, length);
    OGMeekClientDestroy(client);
    return result;
}

static int OGSnowflakeArmor(uint8_t *response, size_t *length)
{
    response[*length] = 0;
    char *open = strcasestr((char *)response, "<pre");
    char *begin = open ? strchr(open, '>') : NULL;
    char *end = begin ? strcasestr(begin, "</pre") : NULL;
    if (!end) return 0;
    size_t compact = 0;
    for (char *c = begin + 1; c < end; ++c)
        if (*c != ' ' && *c != '\t' && *c != '\r' && *c != '\n' && *c != '\f') response[compact++] = (uint8_t)*c;
    if (!compact || response[0] != '0') return 0;
    size_t decoded = 0;
    uint8_t *output = malloc(compact);
    int result = output && VLDecodeBase64Bytes((const char *)response + 1, compact - 1, output, compact, &decoded) &&
        decoded < OGSnowflakeResponseLimit;
    if (result) {
        memcpy(response, output, decoded);
        *length = decoded;
    }
    free(output);
    return result;
}

static int OGSnowflakeExchangeAMP(OGSnowflakeSession *session, const char *body, size_t size, uint8_t *response, size_t *length)
{
    const OGSnowflakeTarget *target = session->target;
    size_t capacity = strlen(session->ampPath) + size * 4 / 3 + 64;
    char *path = malloc(capacity);
    uint8_t breaker[9];
    char breakerText[16];
    int result = 0;
    arc4random_buf(breaker, sizeof(breaker));
    if (path && OGSnowflakeBase64URL(breaker, sizeof(breaker), breakerText, sizeof(breakerText))) {
        size_t prefix = (size_t)snprintf(path, capacity, "%s0%s/", session->ampPath, breakerText);
        if (prefix < capacity && OGSnowflakeBase64URL((const uint8_t *)body, size, path + prefix, capacity - prefix)) {
            const char *front = session->frontCount ? session->fronts[OGCoreRandomUniform((uint32_t)session->frontCount)] : session->ampHost;
            OGMeekTarget meek = {session->ampHost, session->ampPath, front, session->ampPort, target->trust, target->cancelled, target->context};
            OGMeekClient *client = OGMeekClientCreate(&meek);
            result = client && OGMeekClientRequest(client, "GET", path, "", NULL, 0, response, OGSnowflakeResponseLimit, length) &&
                OGSnowflakeArmor(response, length);
            OGMeekClientDestroy(client);
        }
    }
    free(path);
    return result;
}

static size_t OGSnowflakeFormValue(const char *text, char *out, size_t capacity)
{
    static const char digits[] = "0123456789ABCDEF";
    size_t length = 0;
    for (const unsigned char *c = (const unsigned char *)text; *c; ++c) {
        int plain = (*c >= 'A' && *c <= 'Z') || (*c >= 'a' && *c <= 'z') || (*c >= '0' && *c <= '9') ||
            *c == '-' || *c == '_' || *c == '.' || *c == '~';
        if (capacity - length <= (plain ? 1u : 3u)) return 0;
        if (plain) {
            out[length++] = (char)*c;
        } else {
            out[length++] = '%';
            out[length++] = digits[*c >> 4];
            out[length++] = digits[*c & 15];
        }
    }
    out[length] = 0;
    return length;
}

static int OGSnowflakeXML(const char *xml, const char *tag, char *out, size_t capacity)
{
    char open[64], close[64];
    snprintf(open, sizeof(open), "<%s>", tag);
    snprintf(close, sizeof(close), "</%s>", tag);
    const char *begin = strstr(xml, open);
    const char *end = begin ? strstr(begin, close) : NULL;
    if (!end) return 0;
    size_t length = 0;
    for (const char *c = begin + strlen(open); c < end; ++c) {
        char value = *c;
        if (*c == '&') {
            const char *semicolon = memchr(c, ';', (size_t)(end - c));
            if (!semicolon) return 0;
            size_t entity = (size_t)(semicolon - c - 1);
            if (entity == 4 && !strncmp(c + 1, "quot", 4)) value = '"';
            else if (entity == 3 && !strncmp(c + 1, "amp", 3)) value = '&';
            else if (entity == 2 && !strncmp(c + 1, "lt", 2)) value = '<';
            else if (entity == 2 && !strncmp(c + 1, "gt", 2)) value = '>';
            else if (entity == 4 && !strncmp(c + 1, "apos", 4)) value = '\'';
            else if (entity > 1 && c[1] == '#') {
                long code = c[2] == 'x' ? strtol(c + 3, NULL, 16) : strtol(c + 2, NULL, 10);
                if (code <= 0 || code > 127) return 0;
                value = (char)code;
            } else return 0;
            c = semicolon;
        }
        if (capacity - length <= 1) return 0;
        out[length++] = value;
    }
    out[length] = 0;
    return 1;
}

static void OGSnowflakeHMAC(const uint8_t *key, size_t keyLength, const char *data, uint8_t out[32])
{
    unsigned length = 32;
    HMAC(EVP_sha256(), key, (int)keyLength, (const unsigned char *)data, strlen(data), out, &length);
}

static int OGSnowflakeSQSCall(OGSnowflakeSession *session, OGMeekClient *client, const char *path, const char *form,
                              uint8_t *response, size_t *length)
{
    time_t now = time(NULL);
    struct tm utc;
    char stamp[20], day[12];
    if (!gmtime_r(&now, &utc) || !strftime(stamp, sizeof(stamp), "%Y%m%dT%H%M%SZ", &utc) ||
        !strftime(day, sizeof(day), "%Y%m%d", &utc)) return 0;
    uint8_t digest[32];
    unsigned digestLength = 0;
    char payloadHash[65], requestHash[65], signature[65];
    if (!EVP_Digest(form, strlen(form), digest, &digestLength, EVP_sha256(), NULL)) return 0;
    OGSnowflakeHexBytes(digest, 32, payloadHash);
    char canonical[2048];
    int size = snprintf(canonical, sizeof(canonical),
                        "POST\n%s\n\ncontent-type:application/x-www-form-urlencoded\nhost:%s\nx-amz-date:%s\n\n"
                        "content-type;host;x-amz-date\n%s", path, session->sqsHost, stamp, payloadHash);
    if (size <= 0 || (size_t)size >= sizeof(canonical) ||
        !EVP_Digest(canonical, (size_t)size, digest, &digestLength, EVP_sha256(), NULL)) return 0;
    OGSnowflakeHexBytes(digest, 32, requestHash);
    char scope[160], sign[512];
    snprintf(scope, sizeof(scope), "%s/%s/sqs/aws4_request", day, session->sqsRegion);
    snprintf(sign, sizeof(sign), "AWS4-HMAC-SHA256\n%s\n%s\n%s", stamp, scope, requestHash);
    char secret[160];
    snprintf(secret, sizeof(secret), "AWS4%s", session->sqsSecret);
    uint8_t key[32];
    OGSnowflakeHMAC((const uint8_t *)secret, strlen(secret), day, key);
    OGSnowflakeHMAC(key, 32, session->sqsRegion, key);
    OGSnowflakeHMAC(key, 32, "sqs", key);
    OGSnowflakeHMAC(key, 32, "aws4_request", key);
    OGSnowflakeHMAC(key, 32, sign, digest);
    OGSnowflakeHexBytes(digest, 32, signature);
    char headers[768];
    size = snprintf(headers, sizeof(headers),
                    "Content-Type: application/x-www-form-urlencoded\r\nX-Amz-Date: %s\r\n"
                    "Authorization: AWS4-HMAC-SHA256 Credential=%s/%s, SignedHeaders=content-type;host;x-amz-date, Signature=%s\r\n",
                    stamp, session->sqsKey, scope, signature);
    if (size <= 0 || (size_t)size >= sizeof(headers)) return 0;
    if (!OGMeekClientRequest(client, "POST", path, headers, (const uint8_t *)form, strlen(form), response,
                             OGSnowflakeResponseLimit, length)) return 0;
    response[*length] = 0;
    return 1;
}

static int OGSnowflakeReceiveSQS(OGSnowflakeSession *session, OGMeekClient *client, const char *clientID, char *form,
                                 size_t capacity, uint8_t *response, size_t *length)
{
    char queue[512], host[256], path[512];
    uint16_t port;
    int found = 0;
    for (int attempt = 0; attempt < OGSnowflakeQueueAttempts && !found && !OGSnowflakeCancelled(session); ++attempt) {
        OGSnowflakeWait(session, 1000);
        snprintf(form, capacity, "Action=GetQueueUrl&QueueName=snowflake-client-%s&Version=2012-11-05", clientID);
        found = OGSnowflakeSQSCall(session, client, "/", form, response, length) &&
            OGSnowflakeXML((const char *)response, "QueueUrl", queue, sizeof(queue));
    }
    if (!found || !OGSnowflakeSplitURL(queue, host, sizeof(host), path, sizeof(path), &port) || strcasecmp(host, session->sqsHost))
        return 0;
    for (int attempt = 0; attempt < OGSnowflakeQueueAttempts && !OGSnowflakeCancelled(session); ++attempt) {
        snprintf(form, capacity, "Action=ReceiveMessage&MaxNumberOfMessages=1&WaitTimeSeconds=15&Version=2012-11-05");
        if (!OGSnowflakeSQSCall(session, client, path, form, response, length)) return 0;
        if (OGSnowflakeXML((const char *)response, "Body", form, capacity)) {
            *length = strlen(form);
            memcpy(response, form, *length + 1);
            return 1;
        }
        OGSnowflakeWait(session, 1000 + attempt * 500);
    }
    return 0;
}

static int OGSnowflakeExchangeSQS(OGSnowflakeSession *session, const char *body, size_t size, uint8_t *response, size_t *length)
{
    const OGSnowflakeTarget *target = session->target;
    OGMeekTarget meek = {session->sqsHost, session->sqsPath, session->sqsHost, 443, target->trust, target->cancelled, target->context};
    OGMeekClient *client = OGMeekClientCreate(&meek);
    size_t capacity = size * 3 + 1024;
    char *form = malloc(capacity);
    char *encoded = malloc(capacity);
    uint8_t id[8];
    char clientID[17];
    int result = 0;
    arc4random_buf(id, sizeof(id));
    OGSnowflakeHexBytes(id, sizeof(id), clientID);
    if (client && form && encoded && OGSnowflakeFormValue(body, encoded, capacity)) {
        int formSize = snprintf(form, capacity, "Action=SendMessage&MessageAttribute.1.Name=ClientID"
                                "&MessageAttribute.1.Value.DataType=String&MessageAttribute.1.Value.StringValue=%s"
                                "&MessageBody=%s&Version=2012-11-05", clientID, encoded);
        result = formSize > 0 && (size_t)formSize < capacity &&
            OGSnowflakeSQSCall(session, client, session->sqsPath, form, response, length) &&
            OGSnowflakeReceiveSQS(session, client, clientID, form, capacity, response, length);
    }
    OGMeekClientDestroy(client);
    free(form);
    free(encoded);
    return result;
}

static int OGSnowflakeRendezvous(OGSnowflakeSession *session, TGIOS6DataChannel *channel, char *answer)
{
    const OGSnowflakeTarget *target = session->target;
    char *sdp = malloc(OGSnowflakeTextLimit);
    char *inner = malloc(OGSnowflakeTextLimit);
    char *offer = malloc(OGSnowflakeTextLimit);
    char *body = malloc(OGSnowflakeTextLimit);
    uint8_t *response = malloc(OGSnowflakeResponseLimit + 1);
    int result = 0;
    if (!sdp || !inner || !offer || !body || !response) goto done;
    if (!OGSnowflakeEscape(TGIOS6DataChannelOffer(channel), sdp, OGSnowflakeTextLimit)) goto done;
    int size = snprintf(inner, OGSnowflakeTextLimit, "{\"type\":\"offer\",\"sdp\":\"%s\"}", sdp);
    if (size <= 0 || size >= OGSnowflakeTextLimit || !OGSnowflakeEscape(inner, offer, OGSnowflakeTextLimit)) goto done;
    size = snprintf(body, OGSnowflakeTextLimit, "1.0\n{\"offer\":\"%s\",\"nat\":\"%s\",\"fingerprint\":\"%s\"}", offer,
                    session->unrestricted ? "unrestricted" : "unknown", target->fingerprint ? target->fingerprint : "");
    if (size <= 0 || size >= OGSnowflakeTextLimit) goto done;
    size_t length = 0;
    int exchanged = session->kind == OGSnowflakeRendezvousSQS ? OGSnowflakeExchangeSQS(session, body, (size_t)size, response, &length) :
        session->kind == OGSnowflakeRendezvousAMP ? OGSnowflakeExchangeAMP(session, body, (size_t)size, response, &length) :
        OGSnowflakeExchangeHTTP(session, body, (size_t)size, response, &length);
    if (!exchanged) goto done;
    response[length] = 0;
    result = OGSnowflakeString((const char *)response, "answer", inner, OGSnowflakeTextLimit) &&
        OGSnowflakeString(inner, "sdp", answer, OGSnowflakeTextLimit);
done:
    free(sdp);
    free(inner);
    free(offer);
    free(body);
    free(response);
    return result;
}

static int OGSnowflakeDial(OGSnowflakeSession *session)
{
    if (!session->stunCount) return 0;
    TGIOS6DataChannel *channel = TGIOS6DataChannelCreate(session->stun, (size_t)session->stunCount, OGSnowflakeGatherMilliseconds,
                                                         session->target->cancelled, session->target->context);
    if (!channel) return 0;
    char *answer = malloc(OGSnowflakeTextLimit);
    int fd = -1;
    if (answer && OGSnowflakeRendezvous(session, channel, answer)) {
        fd = TGIOS6DataChannelConnect(channel, answer, OGSnowflakeOpenMilliseconds);
        if (fd < 0) session->unrestricted = 0;
    }
    free(answer);
    if (fd < 0) {
        TGIOS6DataChannelDestroy(channel);
        return 0;
    }
    session->channel = channel;
    session->peer = fd;
    session->outputStart = session->outputEnd = 0;
    session->inputLength = 0;
    return 1;
}

static int OGSnowflakeStart(OGSnowflakeSession *session, const OGSnowflakeTarget *target)
{
    memset(session, 0, sizeof(*session));
    session->target = target;
    session->peer = -1;
    session->unrestricted = 1;
    if (target->sqsQueue && *target->sqsQueue) {
        if (!OGSnowflakeParseSQS(session, target->sqsQueue, target->sqsCredentials)) return 0;
        session->kind = OGSnowflakeRendezvousSQS;
    } else {
        if (!OGSnowflakeParseBroker(session, target->broker)) return 0;
        if (target->ampCache && *target->ampCache) {
            if (!OGSnowflakeParseAMP(session, target->ampCache)) return 0;
            session->kind = OGSnowflakeRendezvousAMP;
        }
    }
    OGSnowflakeParseFronts(session, target->fronts);
    OGSnowflakeResolveStun(session, target->ice);
    return session->stunCount > 0;
}

static void OGSnowflakeWait(const OGSnowflakeSession *session, int milliseconds)
{
    uint32_t start = OGTurboClock();
    while (!OGSnowflakeCancelled(session) && (int)(OGTurboClock() - start) < milliseconds) poll(NULL, 0, 100);
}

int OGSnowflakeRelay(int local, const OGSnowflakeTarget *target)
{
    OGSnowflakeSession session;
    if (local < 0 || !target || !OGSnowflakeStart(&session, target)) return 0;
    session.output = malloc(OGSnowflakeOutputLimit);
    session.input = malloc(OGSnowflakeInputLimit);
    arc4random_buf(session.clientID, sizeof(session.clientID));
    session.turbo = session.output && session.input ?
        OGTurboCreate(OGSnowflakeMTU, OGSnowflakeWindow, NULL, OGSnowflakeOutput, &session) : NULL;
    int delivered = 0, failures = 0, peerDelivered = 0;
    uint32_t lastReceive = 0;
    while (session.turbo && !OGSnowflakeCancelled(&session)) {
        if (session.peer < 0) {
            if (failures >= OGSnowflakeDialAttempts) break;
            if (!OGSnowflakeDial(&session)) {
                ++failures;
                OGSnowflakeWait(&session, OGSnowflakeRetryMilliseconds);
                continue;
            }
            OGSnowflakeQueue(&session, OGSnowflakeToken, sizeof(OGSnowflakeToken));
            OGSnowflakeQueue(&session, session.clientID, sizeof(session.clientID));
            OGTurboKick(session.turbo);
            lastReceive = OGTurboClock();
            peerDelivered = 0;
        }
        int wait = 100;
        if (!OGTurboUpdate(session.turbo, &wait)) break;
        if (!OGSnowflakeFlush(&session)) {
            OGSnowflakeDisconnect(&session);
            ++failures;
            continue;
        }
        struct pollfd items[2] = {{local, OGTurboLocalEvents(session.turbo), 0},
                                  {session.peer, (short)(POLLIN | (session.outputStart < session.outputEnd ? POLLOUT : 0)), 0}};
        int ready = poll(items, 2, wait);
        if (ready < 0 && errno != EINTR) break;
        int lost = 0;
        if (ready > 0 && (items[1].revents & (POLLIN | POLLHUP | POLLERR | POLLNVAL))) {
            for (;;) {
                ssize_t received = recv(session.peer, session.input + session.inputLength,
                                        OGSnowflakeInputLimit - session.inputLength, MSG_DONTWAIT);
                if (received < 0 && errno == EINTR) continue;
                if (received < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) break;
                if (received <= 0) {
                    lost = 1;
                    break;
                }
                session.inputLength += (size_t)received;
                lastReceive = OGTurboClock();
                failures = 0;
                delivered = 1;
                peerDelivered = 1;
                if (!OGSnowflakeDecode(&session)) {
                    lost = 1;
                    break;
                }
            }
        }
        if (!lost && !OGSnowflakeFlush(&session)) lost = 1;
        if (!lost && OGTurboClock() - lastReceive > OGSnowflakeStaleMilliseconds) lost = 1;
        if (lost) {
            OGSnowflakeDisconnect(&session);
            if (!peerDelivered) ++failures;
        }
        if (!OGTurboPump(session.turbo, local, ready > 0 ? items[0].revents : 0)) break;
        if (session.peer >= 0 && !OGSnowflakeFlush(&session)) OGSnowflakeDisconnect(&session);
    }
    OGSnowflakeDisconnect(&session);
    OGTurboDestroy(session.turbo);
    free(session.output);
    free(session.input);
    return delivered;
}

int OGSnowflakeProbe(const OGSnowflakeTarget *target)
{
    OGSnowflakeSession session;
    if (!target || !OGSnowflakeStart(&session, target)) return 0;
    int result = OGSnowflakeDial(&session);
    OGSnowflakeDisconnect(&session);
    return result;
}
#endif
