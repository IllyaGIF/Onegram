#ifndef ONEGRAM_ARMV6
#include "OGMeek.h"
#include "OGCoreSocket.h"
#include "OGCoreStream.h"
#include "OGCoreSupport.h"
#include <errno.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/time.h>
#include <unistd.h>

enum {
    OGMeekPayloadLimit = 0x10000,
    OGMeekInitialInterval = 100,
    OGMeekMaximumInterval = 5000,
    OGMeekAttempts = 3
};

typedef struct {
    int fd;
    OGCoreTLS *tls;
    uint8_t input[16384];
    size_t start;
    size_t end;
} OGMeekConnection;

typedef struct {
    int fd;
    uint8_t *buffer;
    size_t capacity;
    size_t length;
} OGMeekSink;

struct OGMeekClient {
    OGMeekTarget target;
    OGMeekConnection connection;
};

static int OGMeekCancelled(const OGMeekTarget *target)
{
    return target->cancelled && target->cancelled(target->context);
}

static void OGMeekDisconnect(OGMeekConnection *connection)
{
    OGCoreTLSClose(connection->tls);
    connection->tls = NULL;
    if (connection->fd >= 0) close(connection->fd);
    connection->fd = -1;
    connection->start = connection->end = 0;
}

static int OGMeekConnect(OGMeekConnection *connection, const OGMeekTarget *target)
{
    static const char *const protocols[] = {"http/1.1"};
    connection->fd = OGCoreSocketConnectCancellable(target->front, target->port ? target->port : 443, 12, NULL, NULL,
                                                    target->cancelled, target->context);
    if (connection->fd < 0) return 0;
    struct timeval timeout = {20, 0};
    if (setsockopt(connection->fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout)) ||
        setsockopt(connection->fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout))) {
        OGMeekDisconnect(connection);
        return 0;
    }
    OGCoreTLSOptions options;
    OGCoreTLSReport report;
    memset(&options, 0, sizeof(options));
    options.serverName = target->front;
    options.names = protocols;
    options.nameCount = 1;
    options.trust = target->trust;
    options.timeoutSeconds = 15;
    options.cancelled = target->cancelled;
    options.cancelContext = target->context;
    connection->tls = OGCoreTLSConnect(connection->fd, &options, &report);
    if (!connection->tls || !report.verified) {
        OGMeekDisconnect(connection);
        return 0;
    }
    return 1;
}

static int OGMeekFill(OGMeekConnection *connection, const OGMeekTarget *target)
{
    if (connection->start == connection->end) connection->start = connection->end = 0;
    if (connection->end == sizeof(connection->input)) {
        if (!connection->start) return 0;
        memmove(connection->input, connection->input + connection->start, connection->end - connection->start);
        connection->end -= connection->start;
        connection->start = 0;
    }
    while (!OGMeekCancelled(target)) {
        ssize_t n = OGCoreTLSRead(connection->tls, connection->input + connection->end, sizeof(connection->input) - connection->end);
        if (n == OGCoreStreamAgain) continue;
        if (n <= 0) return 0;
        connection->end += (size_t)n;
        return 1;
    }
    return 0;
}

static int OGMeekLine(OGMeekConnection *connection, const OGMeekTarget *target, char *line, size_t capacity)
{
    for (;;) {
        uint8_t *begin = connection->input + connection->start;
        size_t available = connection->end - connection->start;
        for (size_t i = 0; i + 1 < available; ++i) {
            if (begin[i] != '\r' || begin[i + 1] != '\n') continue;
            if (i >= capacity) return 0;
            memcpy(line, begin, i);
            line[i] = 0;
            connection->start += i + 2;
            return 1;
        }
        if (available >= capacity || !OGMeekFill(connection, target)) return 0;
    }
}

static int OGMeekSend(int fd, const uint8_t *bytes, size_t count)
{
    if (fd < 0) return 1;
    while (count) {
        ssize_t n = OGCoreSocketSend(fd, bytes, count);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return 0;
        bytes += n;
        count -= (size_t)n;
    }
    return 1;
}

static int OGMeekDeliver(OGMeekSink *sink, const uint8_t *bytes, size_t count)
{
    if (!sink->buffer) return OGMeekSend(sink->fd, bytes, count);
    if (sink->capacity - sink->length < count) return 0;
    memcpy(sink->buffer + sink->length, bytes, count);
    sink->length += count;
    return 1;
}

static int OGMeekForward(OGMeekConnection *connection, const OGMeekTarget *target, uint64_t count, int untilClosed,
                         OGMeekSink *sink, size_t *received)
{
    while (count || untilClosed) {
        if (connection->start == connection->end && !OGMeekFill(connection, target)) return untilClosed;
        size_t available = connection->end - connection->start;
        size_t take = untilClosed || available < count ? available : (size_t)count;
        if (!OGMeekDeliver(sink, connection->input + connection->start, take)) return 0;
        connection->start += take;
        if (!untilClosed) count -= take;
        *received += take;
    }
    return 1;
}

static int OGMeekExchange(OGMeekConnection *connection, const OGMeekTarget *target, const char *method, const char *path,
                          const char *headers, const uint8_t *body, size_t length, OGMeekSink *sink, size_t *received)
{
    char line[4096];
    int post = strcmp(method, "GET") != 0;
    size_t requestCapacity = strlen(method) + strlen(path) + strlen(target->host) + strlen(headers) + 96;
    char *request = malloc(requestCapacity);
    if (!request) return 0;
    int size = post ? snprintf(request, requestCapacity, "%s %s HTTP/1.1\r\nHost: %s\r\n%sContent-Length: %lu\r\n\r\n",
                               method, path, target->host, headers, (unsigned long)length) :
                      snprintf(request, requestCapacity, "%s %s HTTP/1.1\r\nHost: %s\r\n%s\r\n", method, path, target->host, headers);
    int written = size > 0 && (size_t)size < requestCapacity && OGCoreTLSWrite(connection->tls, (const uint8_t *)request, (size_t)size);
    free(request);
    if (!written || (post && length && !OGCoreTLSWrite(connection->tls, body, length))) return -1;
    if (!OGMeekLine(connection, target, line, sizeof(line))) return -1;
    int status = 0;
    if (sscanf(line, "HTTP/1.%*d %d", &status) != 1 || status != 200) return 0;
    long long contentLength = -1;
    int chunked = 0, closing = 0;
    for (;;) {
        if (!OGMeekLine(connection, target, line, sizeof(line))) return 0;
        if (!line[0]) break;
        char *colon = strchr(line, ':');
        if (!colon) return 0;
        *colon = 0;
        char *value = colon + 1;
        while (*value == ' ' || *value == '\t') ++value;
        if (!strcasecmp(line, "Content-Length")) {
            char *end = NULL;
            contentLength = strtoll(value, &end, 10);
            if (end == value || contentLength < 0) return 0;
        } else if (!strcasecmp(line, "Transfer-Encoding")) {
            chunked = strcasestr(value, "chunked") != NULL;
        } else if (!strcasecmp(line, "Connection")) {
            closing = strcasestr(value, "close") != NULL;
        }
    }
    if (chunked) {
        for (;;) {
            if (!OGMeekLine(connection, target, line, sizeof(line))) return 0;
            char *end = NULL;
            unsigned long long chunk = strtoull(line, &end, 16);
            if (end == line) return 0;
            if (!chunk) break;
            if (!OGMeekForward(connection, target, chunk, 0, sink, received) ||
                !OGMeekLine(connection, target, line, sizeof(line)) || line[0]) return 0;
        }
        do {
            if (!OGMeekLine(connection, target, line, sizeof(line))) return 0;
        } while (line[0]);
    } else if (contentLength >= 0) {
        if (!OGMeekForward(connection, target, (uint64_t)contentLength, 0, sink, received)) return 0;
    } else {
        if (!OGMeekForward(connection, target, 0, 1, sink, received)) return 0;
        closing = 1;
    }
    if (closing) OGMeekDisconnect(connection);
    return 1;
}

static int OGMeekRoundTrip(OGMeekConnection *connection, const OGMeekTarget *target, const char *method, const char *path,
                           const char *headers, const uint8_t *body, size_t length, OGMeekSink *sink, size_t *received)
{
    int result = -1;
    size_t start = sink->length;
    for (int attempt = 0; attempt < OGMeekAttempts && result < 0 && !OGMeekCancelled(target); ++attempt) {
        if (!connection->tls && !OGMeekConnect(connection, target)) continue;
        sink->length = start;
        result = OGMeekExchange(connection, target, method, path, headers, body, length, sink, received);
        if (result <= 0) OGMeekDisconnect(connection);
    }
    return result > 0;
}

static void OGMeekSessionHeaders(char headers[96])
{
    static const char digits[] = "0123456789abcdef";
    char session[17];
    for (int i = 0; i < 16; ++i) session[i] = digits[OGCoreRandomUniform(16)];
    session[16] = 0;
    snprintf(headers, 96, "X-Session-Id: %s\r\nContent-Type: application/octet-stream\r\n", session);
}

int OGMeekRelay(int local, const OGMeekTarget *target)
{
    if (local < 0 || !target || !target->host || !target->path || !target->front) return 0;
    uint8_t *payload = malloc(OGMeekPayloadLimit);
    if (!payload) return 0;
    char headers[96];
    OGMeekSessionHeaders(headers);
    OGMeekConnection connection;
    memset(&connection, 0, sizeof(connection));
    connection.fd = -1;
    OGMeekSink sink = {local, NULL, 0, 0};
    int interval = 0, delivered = 0;
    while (!OGMeekCancelled(target)) {
        struct pollfd item = {local, POLLIN, 0};
        int ready = poll(&item, 1, interval);
        if (ready < 0 && errno == EINTR) continue;
        if (ready < 0 || (item.revents & (POLLERR | POLLNVAL))) break;
        size_t length = 0;
        int closed = 0;
        while (ready > 0 && length < OGMeekPayloadLimit) {
            ssize_t n = recv(local, payload + length, OGMeekPayloadLimit - length, MSG_DONTWAIT);
            if (n > 0) {
                length += (size_t)n;
                continue;
            }
            if (n < 0 && errno == EINTR) continue;
            if (!n) closed = 1;
            break;
        }
        if (closed && !length) break;
        size_t received = 0;
        if (!OGMeekRoundTrip(&connection, target, "POST", target->path, headers, payload, length, &sink, &received)) break;
        delivered = 1;
        if (closed) break;
        if (received) interval = 0;
        else if (length) interval = OGMeekInitialInterval;
        else interval = interval < OGMeekInitialInterval ? OGMeekInitialInterval :
            (interval * 3 / 2 > OGMeekMaximumInterval ? OGMeekMaximumInterval : interval * 3 / 2);
    }
    OGMeekDisconnect(&connection);
    free(payload);
    return delivered;
}

int OGMeekProbe(const OGMeekTarget *target)
{
    if (!target || !target->host || !target->path || !target->front) return 0;
    char headers[96];
    OGMeekSessionHeaders(headers);
    OGMeekConnection connection;
    memset(&connection, 0, sizeof(connection));
    connection.fd = -1;
    OGMeekSink sink = {-1, NULL, 0, 0};
    size_t received = 0;
    int result = OGMeekConnect(&connection, target) &&
        OGMeekExchange(&connection, target, "POST", target->path, headers, NULL, 0, &sink, &received) > 0;
    OGMeekDisconnect(&connection);
    return result;
}

OGMeekClient *OGMeekClientCreate(const OGMeekTarget *target)
{
    if (!target || !target->host || !target->path || !target->front) return NULL;
    OGMeekClient *client = calloc(1, sizeof(OGMeekClient));
    if (!client) return NULL;
    client->target = *target;
    client->connection.fd = -1;
    return client;
}

int OGMeekClientRequest(OGMeekClient *client, const char *method, const char *path, const char *headers,
                        const uint8_t *body, size_t length, uint8_t *response, size_t capacity, size_t *responseLength)
{
    if (!client || !method || !path || !response) return 0;
    OGMeekSink sink = {-1, response, capacity, 0};
    size_t received = 0;
    int result = OGMeekRoundTrip(&client->connection, &client->target, method, path, headers ? headers : "", body, length,
                                 &sink, &received);
    *responseLength = sink.length;
    return result;
}

int OGMeekClientPost(OGMeekClient *client, const char *headers, const uint8_t *body, size_t length,
                     uint8_t *response, size_t capacity, size_t *responseLength)
{
    return client && OGMeekClientRequest(client, "POST", client->target.path, headers, body, length, response, capacity,
                                         responseLength);
}

void OGMeekClientDestroy(OGMeekClient *client)
{
    if (!client) return;
    OGMeekDisconnect(&client->connection);
    free(client);
}
#endif
