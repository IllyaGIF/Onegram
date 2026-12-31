#include "OGCoreHTTPSFetch.h"
#include "OGCoreSocket.h"
#include "OGCoreGitHubTLSRoots.h"
#include "OGCoreTLSRoots.h"
#include "../submodules/MtProtoKit/MTProtoKit/MTOnegramCoreTLSRoots.h"
#include "../submodules/MtProtoKit/thirdparty/AsyncSocket/GCDAsyncSocketOpenSSL.h"

#include <openssl/err.h>
#include <openssl/pem.h>
#include <openssl/ssl.h>
#include <openssl/x509v3.h>

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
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

enum {
    OGCoreFetchBufferCapacity = 16384,
    OGCoreFetchLineCapacity = 8192,
    OGCoreFetchHeadLimit = 65536,
    OGCoreFetchPollSliceMilliseconds = 250,
    OGCoreFetchDefaultIdleTimeoutSeconds = 30
};

typedef struct {
    const OGCoreFetchRequest *request;
    int fd;
    SSL *ssl;
    double deadline;
    double headDeadline;
    size_t start;
    size_t end;
    int finished;
    uint64_t delivered;
    uint8_t buffer[OGCoreFetchBufferCapacity];
} OGCoreFetchConnection;

static SSL_CTX *OGCoreFetchSharedContext = NULL;
static pthread_once_t OGCoreFetchContextOnce = PTHREAD_ONCE_INIT;

static void OGCoreFetchAddRoots(X509_STORE *store, const char *pem)
{
    BIO *bio = BIO_new_mem_buf((void *)pem, -1);
    X509 *certificate = NULL;
    if (bio == NULL)
        return;
    while ((certificate = PEM_read_bio_X509(bio, NULL, NULL, NULL)) != NULL)
    {
        X509_STORE_add_cert(store, certificate);
        X509_free(certificate);
    }
    BIO_free(bio);
    ERR_clear_error();
}

static void OGCoreFetchCreateContext(void)
{
    SSL_CTX *context = NULL;
    X509_STORE *store = NULL;

    GCDAsyncSocketInitializeOpenSSL();
    context = SSL_CTX_new(TLS_client_method());
    if (context == NULL)
        return;
    if (SSL_CTX_set_min_proto_version(context, TLS1_2_VERSION) != 1)
    {
        SSL_CTX_free(context);
        ERR_clear_error();
        return;
    }

    SSL_CTX_set_options(context, SSL_OP_ALL | SSL_OP_NO_COMPRESSION | SSL_OP_IGNORE_UNEXPECTED_EOF);
    SSL_CTX_set_mode(context, SSL_MODE_ACCEPT_MOVING_WRITE_BUFFER);
    if (SSL_CTX_set_cipher_list(context, "ECDHE+AESGCM:ECDHE+AES:DHE+AESGCM:DHE+AES:!aNULL:!eNULL:!MD5:!RC4:!3DES:!DES") != 1)
    {
        SSL_CTX_free(context);
        ERR_clear_error();
        return;
    }
    SSL_CTX_set_verify(context, SSL_VERIFY_PEER, NULL);
    SSL_CTX_set_verify_depth(context, 8);

    store = SSL_CTX_get_cert_store(context);
    X509_STORE_set_flags(store, X509_V_FLAG_TRUSTED_FIRST);
    OGCoreFetchAddRoots(store, OGCoreGitHubTLSRoots);
    OGCoreFetchAddRoots(store, OGCoreTLSRoots);
    OGCoreFetchAddRoots(store, MTOnegramCoreTLSRoots);

    OGCoreFetchSharedContext = context;
}

static uint16_t OGCoreFetchPort(const OGCoreFetchRequest *request)
{
    return request->port != 0 ? request->port : (request->cleartext ? 80 : 443);
}

static double OGCoreFetchNow(void)
{
    struct timeval now;
    gettimeofday(&now, NULL);
    return (double)now.tv_sec + (double)now.tv_usec / 1000000.0;
}

static double OGCoreFetchIdleTimeout(const OGCoreFetchConnection *connection)
{
    return (double)(connection->request->idleTimeoutSeconds > 0 ? connection->request->idleTimeoutSeconds : OGCoreFetchDefaultIdleTimeoutSeconds);
}

static void OGCoreFetchResetDeadline(OGCoreFetchConnection *connection)
{
    connection->deadline = OGCoreFetchNow() + OGCoreFetchIdleTimeout(connection);
}

static int OGCoreFetchIsCancelled(const OGCoreFetchConnection *connection)
{
    const OGCoreFetchRequest *request = connection->request;
    return request->isCancelled != NULL && request->isCancelled(request->context) != 0;
}

static OGCoreFetchStatus OGCoreFetchWait(OGCoreFetchConnection *connection, short events)
{
    for (;;)
    {
        struct pollfd descriptor;
        double remaining = 0.0;
        int milliseconds = 0;
        int result = 0;

        if (OGCoreFetchIsCancelled(connection))
            return OGCoreFetchStatusCancelled;

        remaining = (connection->headDeadline > 0.0 && connection->headDeadline < connection->deadline ? connection->headDeadline : connection->deadline) - OGCoreFetchNow();
        if (remaining <= 0.0)
            return OGCoreFetchStatusTimeout;

        milliseconds = remaining * 1000.0 < (double)OGCoreFetchPollSliceMilliseconds ? (int)(remaining * 1000.0) + 1 : OGCoreFetchPollSliceMilliseconds;
        descriptor.fd = connection->fd;
        descriptor.events = events;
        descriptor.revents = 0;
        result = poll(&descriptor, 1, milliseconds);
        if (result > 0)
            return OGCoreFetchStatusOK;
        if (result < 0 && errno != EINTR)
            return OGCoreFetchStatusIO;
    }
}

static short OGCoreFetchEventsForSSLError(int error)
{
    if (error == SSL_ERROR_WANT_READ)
        return POLLIN;
    if (error == SSL_ERROR_WANT_WRITE)
        return POLLOUT;
    return 0;
}

static OGCoreFetchStatus OGCoreFetchSendRaw(OGCoreFetchConnection *connection, const uint8_t *bytes, size_t length)
{
    while (length > 0)
    {
        ssize_t written = send(connection->fd, bytes, length, 0);
        if (written > 0)
        {
            bytes += written;
            length -= (size_t)written;
            continue;
        }
        if (written < 0 && errno == EINTR)
            continue;
        if (written < 0 && (errno == EAGAIN || errno == EWOULDBLOCK))
        {
            OGCoreFetchStatus status = OGCoreFetchWait(connection, POLLOUT);
            if (status != OGCoreFetchStatusOK)
                return status;
            continue;
        }
        return OGCoreFetchStatusIO;
    }
    return OGCoreFetchStatusOK;
}

static OGCoreFetchStatus OGCoreFetchReceiveRaw(OGCoreFetchConnection *connection, uint8_t *bytes, size_t length)
{
    while (length > 0)
    {
        ssize_t received = recv(connection->fd, bytes, length, 0);
        if (received > 0)
        {
            bytes += received;
            length -= (size_t)received;
            continue;
        }
        if (received < 0 && errno == EINTR)
            continue;
        if (received < 0 && (errno == EAGAIN || errno == EWOULDBLOCK))
        {
            OGCoreFetchStatus status = OGCoreFetchWait(connection, POLLIN);
            if (status != OGCoreFetchStatusOK)
                return status;
            continue;
        }
        return OGCoreFetchStatusIO;
    }
    return OGCoreFetchStatusOK;
}

static OGCoreFetchStatus OGCoreFetchOpenSOCKSTunnel(OGCoreFetchConnection *connection)
{
    const OGCoreFetchRequest *request = connection->request;
    uint16_t port = OGCoreFetchPort(request);
    size_t hostLength = strlen(request->host);
    uint8_t message[262];
    uint8_t reply[4];
    size_t addressLength = 0;
    OGCoreFetchStatus status = OGCoreFetchStatusOK;

    if (hostLength == 0 || hostLength > 255)
        return OGCoreFetchStatusInvalidArgument;
    OGCoreFetchResetDeadline(connection);
    message[0] = 5;
    message[1] = 1;
    message[2] = 0;
    status = OGCoreFetchSendRaw(connection, message, 3);
    if (status == OGCoreFetchStatusOK)
        status = OGCoreFetchReceiveRaw(connection, reply, 2);
    if (status != OGCoreFetchStatusOK)
        return status;
    if (reply[0] != 5 || reply[1] != 0)
        return OGCoreFetchStatusConnect;

    message[0] = 5;
    message[1] = 1;
    message[2] = 0;
    message[3] = 3;
    message[4] = (uint8_t)hostLength;
    memcpy(message + 5, request->host, hostLength);
    message[5 + hostLength] = (uint8_t)(port >> 8);
    message[6 + hostLength] = (uint8_t)port;
    status = OGCoreFetchSendRaw(connection, message, 7 + hostLength);
    if (status == OGCoreFetchStatusOK)
        status = OGCoreFetchReceiveRaw(connection, reply, 4);
    if (status != OGCoreFetchStatusOK)
        return status;
    if (reply[0] != 5 || reply[1] != 0)
        return OGCoreFetchStatusConnect;
    if (reply[3] == 1)
        addressLength = 4;
    else if (reply[3] == 4)
        addressLength = 16;
    else if (reply[3] == 3)
    {
        status = OGCoreFetchReceiveRaw(connection, reply, 1);
        if (status != OGCoreFetchStatusOK)
            return status;
        addressLength = reply[0];
    }
    else
        return OGCoreFetchStatusProtocol;
    return OGCoreFetchReceiveRaw(connection, message, addressLength + 2);
}

static OGCoreFetchStatus OGCoreFetchConnect(OGCoreFetchConnection *connection)
{
    const OGCoreFetchRequest *request = connection->request;
    const char *host = request->socksPort != 0 ? "127.0.0.1" : request->host;
    uint16_t port = request->socksPort != 0 ? request->socksPort : OGCoreFetchPort(request);
    OGCoreSocketAddress addresses[OGCoreSocketAddressLimit];
    int addressCount;
    OGCoreFetchStatus status = OGCoreFetchStatusConnect;

    addressCount = OGCoreSocketResolve(host, port, OGCoreFetchIdleTimeout(connection), addresses, OGCoreSocketAddressLimit, NULL);
    if (addressCount == 0)
        return OGCoreFetchIsCancelled(connection) ? OGCoreFetchStatusCancelled : OGCoreFetchStatusResolve;
    OGCoreSocketOrderAddresses(addresses, addressCount, OGCoreSocketPreferredFamily(host));

    for (int index = 0; index < addressCount; index++)
    {
        const OGCoreSocketAddress *address = &addresses[index];
        int fd = socket(address->storage.ss_family, SOCK_STREAM, IPPROTO_TCP);
        int flags = 0;
        if (fd < 0)
            continue;
#ifdef SO_NOSIGPIPE
        {
            int enabled = 1;
            setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, sizeof(enabled));
        }
#endif
        flags = fcntl(fd, F_GETFL, 0);
        if (flags < 0 || fcntl(fd, F_SETFL, flags | O_NONBLOCK) < 0)
        {
            close(fd);
            continue;
        }

        connection->fd = fd;
        OGCoreFetchResetDeadline(connection);
        if (connect(fd, (const struct sockaddr *)&address->storage, address->length) == 0)
        {
            status = OGCoreFetchStatusOK;
            OGCoreSocketRememberFamily(host, address->storage.ss_family);
            break;
        }
        if (errno == EINPROGRESS)
        {
            OGCoreFetchStatus waitStatus = OGCoreFetchWait(connection, POLLOUT);
            if (waitStatus == OGCoreFetchStatusOK)
            {
                int socketError = 0;
                socklen_t length = sizeof(socketError);
                if (getsockopt(fd, SOL_SOCKET, SO_ERROR, &socketError, &length) == 0 && socketError == 0)
                {
                    status = OGCoreFetchStatusOK;
                    OGCoreSocketRememberFamily(host, address->storage.ss_family);
                    break;
                }
            }
            else if (waitStatus == OGCoreFetchStatusCancelled)
            {
                close(fd);
                connection->fd = -1;
                status = OGCoreFetchStatusCancelled;
                break;
            }
            else if (waitStatus == OGCoreFetchStatusTimeout)
            {
                status = OGCoreFetchStatusTimeout;
            }
        }
        close(fd);
        connection->fd = -1;
    }

    if (status == OGCoreFetchStatusOK && request->socksPort != 0)
        status = OGCoreFetchOpenSOCKSTunnel(connection);
    return status;
}

int OGCoreOpenStream(const OGCoreFetchRequest *request)
{
    if (!request || !request->host || !request->host[0] || !request->port) return -1;
    OGCoreFetchConnection *connection = calloc(1, sizeof(*connection));
    if (!connection) return -1;
    connection->request = request;
    connection->fd = -1;
    OGCoreFetchStatus status = OGCoreFetchConnect(connection);
    int fd = connection->fd;
    free(connection);
    if (status == OGCoreFetchStatusOK) return fd;
    if (fd >= 0) close(fd);
    return -1;
}

static OGCoreFetchStatus OGCoreFetchHandshake(OGCoreFetchConnection *connection)
{
    const char *host = connection->request->host;
    X509_VERIFY_PARAM *parameters = NULL;

    pthread_once(&OGCoreFetchContextOnce, OGCoreFetchCreateContext);
    if (OGCoreFetchSharedContext == NULL)
        return OGCoreFetchStatusTLS;

    connection->ssl = SSL_new(OGCoreFetchSharedContext);
    if (connection->ssl == NULL)
        return OGCoreFetchStatusTLS;
    if (SSL_set_fd(connection->ssl, connection->fd) != 1 || SSL_set_tlsext_host_name(connection->ssl, host) != 1)
        return OGCoreFetchStatusTLS;

    parameters = SSL_get0_param(connection->ssl);
    X509_VERIFY_PARAM_set_hostflags(parameters, X509_CHECK_FLAG_NO_PARTIAL_WILDCARDS);
    if (X509_VERIFY_PARAM_set1_host(parameters, host, 0) != 1)
        return OGCoreFetchStatusTLS;

    OGCoreFetchResetDeadline(connection);
    for (;;)
    {
        int result = 0;
        short events = 0;
        OGCoreFetchStatus status = OGCoreFetchStatusOK;

        ERR_clear_error();
        result = SSL_connect(connection->ssl);
        if (result == 1)
            break;

        events = OGCoreFetchEventsForSSLError(SSL_get_error(connection->ssl, result));
        if (events == 0)
            return SSL_get_verify_result(connection->ssl) != X509_V_OK ? OGCoreFetchStatusCertificate : OGCoreFetchStatusTLS;

        status = OGCoreFetchWait(connection, events);
        if (status != OGCoreFetchStatusOK)
            return status;
    }

    return SSL_get_verify_result(connection->ssl) == X509_V_OK ? OGCoreFetchStatusOK : OGCoreFetchStatusCertificate;
}

static OGCoreFetchStatus OGCoreFetchWrite(OGCoreFetchConnection *connection, const char *bytes, size_t length)
{
    if (connection->ssl == NULL)
        return OGCoreFetchSendRaw(connection, (const uint8_t *)bytes, length);
    while (length > 0)
    {
        int chunk = length > (size_t)INT_MAX ? INT_MAX : (int)length;
        int written = 0;
        short events = 0;
        OGCoreFetchStatus status = OGCoreFetchStatusOK;

        ERR_clear_error();
        written = SSL_write(connection->ssl, bytes, chunk);
        if (written > 0)
        {
            bytes += written;
            length -= (size_t)written;
            OGCoreFetchResetDeadline(connection);
            continue;
        }

        events = OGCoreFetchEventsForSSLError(SSL_get_error(connection->ssl, written));
        if (events == 0)
            return OGCoreFetchStatusIO;
        status = OGCoreFetchWait(connection, events);
        if (status != OGCoreFetchStatusOK)
            return status;
    }
    return OGCoreFetchStatusOK;
}

static OGCoreFetchStatus OGCoreFetchFill(OGCoreFetchConnection *connection)
{
    if (connection->start == connection->end)
    {
        connection->start = 0;
        connection->end = 0;
    }
    else if (connection->start > 0 && connection->end == OGCoreFetchBufferCapacity)
    {
        memmove(connection->buffer, connection->buffer + connection->start, connection->end - connection->start);
        connection->end -= connection->start;
        connection->start = 0;
    }
    if (connection->end == OGCoreFetchBufferCapacity)
        return OGCoreFetchStatusProtocol;

    for (;;)
    {
        int result = 0;
        int error = 0;
        short events = 0;
        OGCoreFetchStatus status = OGCoreFetchStatusOK;

        if (OGCoreFetchIsCancelled(connection))
            return OGCoreFetchStatusCancelled;

        if (connection->ssl == NULL)
        {
            ssize_t received = recv(connection->fd, connection->buffer + connection->end, OGCoreFetchBufferCapacity - connection->end, 0);
            if (received > 0)
            {
                connection->end += (size_t)received;
                OGCoreFetchResetDeadline(connection);
                return OGCoreFetchStatusOK;
            }
            if (received == 0)
            {
                connection->finished = 1;
                return OGCoreFetchStatusOK;
            }
            if (errno == EINTR)
                continue;
            if (errno != EAGAIN && errno != EWOULDBLOCK)
                return OGCoreFetchStatusIO;
            status = OGCoreFetchWait(connection, POLLIN);
            if (status != OGCoreFetchStatusOK)
                return status;
            continue;
        }

        ERR_clear_error();
        result = SSL_read(connection->ssl, connection->buffer + connection->end, (int)(OGCoreFetchBufferCapacity - connection->end));
        if (result > 0)
        {
            connection->end += (size_t)result;
            OGCoreFetchResetDeadline(connection);
            return OGCoreFetchStatusOK;
        }

        error = SSL_get_error(connection->ssl, result);
        if (error == SSL_ERROR_ZERO_RETURN || (error == SSL_ERROR_SYSCALL && result == 0 && ERR_peek_error() == 0))
        {
            connection->finished = 1;
            return OGCoreFetchStatusOK;
        }

        events = OGCoreFetchEventsForSSLError(error);
        if (events == 0)
            return OGCoreFetchStatusIO;
        status = OGCoreFetchWait(connection, events);
        if (status != OGCoreFetchStatusOK)
            return status;
    }
}

static OGCoreFetchStatus OGCoreFetchReadLine(OGCoreFetchConnection *connection, char *line, size_t capacity, size_t *consumed)
{
    for (;;)
    {
        size_t index = 0;
        size_t pending = 0;
        OGCoreFetchStatus status = OGCoreFetchStatusOK;

        for (index = connection->start; index < connection->end; index++)
        {
            if (connection->buffer[index] == '\n')
            {
                size_t length = index - connection->start;
                if (length > 0 && connection->buffer[index - 1] == '\r')
                    length--;
                if (length >= capacity)
                    return OGCoreFetchStatusProtocol;
                memcpy(line, connection->buffer + connection->start, length);
                line[length] = 0;
                if (consumed != NULL)
                    *consumed += index + 1 - connection->start;
                connection->start = index + 1;
                return OGCoreFetchStatusOK;
            }
        }

        pending = connection->end - connection->start;
        if (pending >= capacity)
            return OGCoreFetchStatusProtocol;
        if (connection->finished)
            return OGCoreFetchStatusIO;

        status = OGCoreFetchFill(connection);
        if (status != OGCoreFetchStatusOK)
            return status;
        if (connection->finished && connection->end - connection->start == pending)
            return OGCoreFetchStatusIO;
    }
}

static int OGCoreFetchTextIsSafe(const char *text)
{
    const unsigned char *cursor = (const unsigned char *)text;
    for (; *cursor != 0; cursor++)
    {
        if (*cursor < 0x20 || *cursor == 0x7f)
            return 0;
    }
    return 1;
}

static void OGCoreFetchTrim(char *text)
{
    size_t length = strlen(text);
    while (length > 0 && (text[length - 1] == ' ' || text[length - 1] == '\t'))
        text[--length] = 0;
}

static OGCoreFetchStatus OGCoreFetchReadHead(OGCoreFetchConnection *connection, OGCoreFetchHead *head, int *chunked)
{
    char *line = malloc(OGCoreFetchLineCapacity);
    size_t consumed = 0;
    char *code = NULL;
    char *codeEnd = NULL;
    long statusCode = 0;
    OGCoreFetchStatus status = OGCoreFetchStatusOK;

    if (line == NULL)
        return OGCoreFetchStatusIO;
    connection->headDeadline = OGCoreFetchNow() + OGCoreFetchIdleTimeout(connection);

    do
    {
        status = OGCoreFetchReadLine(connection, line, OGCoreFetchLineCapacity, &consumed);
        if (status != OGCoreFetchStatusOK)
            break;
        if (strncmp(line, "HTTP/1.", 7) != 0 || (code = strchr(line, ' ')) == NULL)
        {
            status = OGCoreFetchStatusProtocol;
            break;
        }
        statusCode = strtol(code + 1, &codeEnd, 10);
        if (codeEnd == code + 1 || statusCode < 100 || statusCode > 599)
        {
            status = OGCoreFetchStatusProtocol;
            break;
        }
        head->statusCode = (int)statusCode;

        for (;;)
        {
            char *colon = NULL;
            char *value = NULL;

            status = OGCoreFetchReadLine(connection, line, OGCoreFetchLineCapacity, &consumed);
            if (status != OGCoreFetchStatusOK)
                break;
            if (consumed > OGCoreFetchHeadLimit)
            {
                status = OGCoreFetchStatusProtocol;
                break;
            }
            if (line[0] == 0)
                break;

            colon = strchr(line, ':');
            if (colon == NULL)
                continue;
            *colon = 0;
            value = colon + 1;
            while (*value == ' ' || *value == '\t')
                value++;
            OGCoreFetchTrim(value);
            if (connection->request->receiveHeader != NULL)
                connection->request->receiveHeader(connection->request->context, line, value);

            if (strcasecmp(line, "Content-Length") == 0)
            {
                char *end = NULL;
                long long length = 0;
                errno = 0;
                length = strtoll(value, &end, 10);
                if (end == value || *end != 0 || errno != 0 || length < 0)
                {
                    status = OGCoreFetchStatusProtocol;
                    break;
                }
                head->contentLength = (int64_t)length;
            }
            else if (strcasecmp(line, "Transfer-Encoding") == 0)
            {
                if (strcasestr(value, "chunked") != NULL)
                    *chunked = 1;
            }
            else if (strcasecmp(line, "Location") == 0)
            {
                size_t length = strlen(value);
                if (length >= OGCoreFetchLocationCapacity)
                {
                    status = OGCoreFetchStatusProtocol;
                    break;
                }
                memcpy(head->location, value, length + 1);
            }
        }
    }
    while (0);

    connection->headDeadline = 0.0;
    free(line);
    return status;
}

static OGCoreFetchStatus OGCoreFetchEmit(OGCoreFetchConnection *connection, const uint8_t *bytes, size_t length, int64_t expectedLength)
{
    const OGCoreFetchRequest *request = connection->request;
    if (request->maximumBodyLength != 0 && connection->delivered + length > request->maximumBodyLength)
        return OGCoreFetchStatusTooLarge;
    connection->delivered += length;
    if (request->receiveBody != NULL && request->receiveBody(request->context, bytes, length, expectedLength) != 0)
        return OGCoreFetchStatusRejected;
    return OGCoreFetchStatusOK;
}

static OGCoreFetchStatus OGCoreFetchReadExactly(OGCoreFetchConnection *connection, uint64_t count, int64_t expectedLength)
{
    while (count > 0)
    {
        size_t available = connection->end - connection->start;
        size_t take = 0;
        OGCoreFetchStatus status = OGCoreFetchStatusOK;

        if (available == 0)
        {
            if (connection->finished)
                return OGCoreFetchStatusIO;
            status = OGCoreFetchFill(connection);
            if (status != OGCoreFetchStatusOK)
                return status;
            continue;
        }

        take = (uint64_t)available < count ? available : (size_t)count;
        status = OGCoreFetchEmit(connection, connection->buffer + connection->start, take, expectedLength);
        if (status != OGCoreFetchStatusOK)
            return status;
        connection->start += take;
        count -= take;
    }
    return OGCoreFetchStatusOK;
}

static OGCoreFetchStatus OGCoreFetchReadUntilClose(OGCoreFetchConnection *connection)
{
    for (;;)
    {
        size_t available = connection->end - connection->start;
        OGCoreFetchStatus status = OGCoreFetchStatusOK;

        if (available == 0)
        {
            if (connection->finished)
                return OGCoreFetchStatusOK;
            status = OGCoreFetchFill(connection);
            if (status != OGCoreFetchStatusOK)
                return status;
            continue;
        }

        status = OGCoreFetchEmit(connection, connection->buffer + connection->start, available, -1);
        if (status != OGCoreFetchStatusOK)
            return status;
        connection->start = connection->end;
    }
}

static OGCoreFetchStatus OGCoreFetchReadChunked(OGCoreFetchConnection *connection)
{
    char line[1024];

    for (;;)
    {
        char *end = NULL;
        unsigned long long size = 0;
        OGCoreFetchStatus status = OGCoreFetchReadLine(connection, line, sizeof(line), NULL);
        if (status != OGCoreFetchStatusOK)
            return status;

        errno = 0;
        size = strtoull(line, &end, 16);
        if (end == line || errno != 0 || (*end != 0 && *end != ';' && *end != ' ' && *end != '\t'))
            return OGCoreFetchStatusProtocol;

        if (size == 0)
        {
            for (;;)
            {
                status = OGCoreFetchReadLine(connection, line, sizeof(line), NULL);
                if (status != OGCoreFetchStatusOK)
                    return status;
                if (line[0] == 0)
                    return OGCoreFetchStatusOK;
            }
        }

        status = OGCoreFetchReadExactly(connection, (uint64_t)size, -1);
        if (status != OGCoreFetchStatusOK)
            return status;
        status = OGCoreFetchReadLine(connection, line, sizeof(line), NULL);
        if (status != OGCoreFetchStatusOK)
            return status;
        if (line[0] != 0)
            return OGCoreFetchStatusProtocol;
    }
}

static char *OGCoreFetchCreateRequestText(const OGCoreFetchRequest *request)
{
    const char *const *header = NULL;
    const char *method = request->method != NULL ? request->method : "GET";
    size_t capacity = strlen(method) + strlen(request->path) + strlen(request->host) + 160;
    size_t length = 0;
    char *text = NULL;
    uint16_t port = OGCoreFetchPort(request);

    for (header = request->headers; header != NULL && *header != NULL; header++)
        capacity += strlen(*header) + 2;

    text = malloc(capacity);
    if (text == NULL)
        return NULL;

    if (port == (request->cleartext ? 80 : 443))
        length = (size_t)snprintf(text, capacity, "%s %s HTTP/1.1\r\nHost: %s\r\nConnection: close\r\nAccept-Encoding: identity\r\n", method, request->path, request->host);
    else
        length = (size_t)snprintf(text, capacity, "%s %s HTTP/1.1\r\nHost: %s:%u\r\nConnection: close\r\nAccept-Encoding: identity\r\n", method, request->path, request->host, (unsigned int)port);

    for (header = request->headers; header != NULL && *header != NULL; header++)
        length += (size_t)snprintf(text + length, capacity - length, "%s\r\n", *header);
    if (request->body != NULL)
        length += (size_t)snprintf(text + length, capacity - length, "Content-Length: %lu\r\n", (unsigned long)request->bodyLength);
    snprintf(text + length, capacity - length, "\r\n");
    return text;
}

OGCoreFetchStatus OGCoreHTTPSFetch(const OGCoreFetchRequest *request, OGCoreFetchHead *head)
{
    OGCoreFetchConnection *connection = NULL;
    const char *const *header = NULL;
    char *requestText = NULL;
    int chunked = 0;
    OGCoreFetchStatus status = OGCoreFetchStatusOK;

    if (head == NULL)
        return OGCoreFetchStatusInvalidArgument;
    memset(head, 0, sizeof(*head));
    head->contentLength = -1;

    if (request == NULL || request->host == NULL || request->host[0] == 0 || request->path == NULL || request->path[0] != '/')
        return OGCoreFetchStatusInvalidArgument;
    if (request->method != NULL && (request->method[0] == 0 || strspn(request->method, "ABCDEFGHIJKLMNOPQRSTUVWXYZ") != strlen(request->method)))
        return OGCoreFetchStatusInvalidArgument;
    if (request->body == NULL && request->bodyLength != 0)
        return OGCoreFetchStatusInvalidArgument;
    if (!OGCoreFetchTextIsSafe(request->host) || !OGCoreFetchTextIsSafe(request->path) || strchr(request->host, ' ') != NULL || strchr(request->path, ' ') != NULL)
        return OGCoreFetchStatusInvalidArgument;
    for (header = request->headers; header != NULL && *header != NULL; header++)
    {
        if (!OGCoreFetchTextIsSafe(*header))
            return OGCoreFetchStatusInvalidArgument;
    }

    connection = calloc(1, sizeof(*connection));
    if (connection == NULL)
        return OGCoreFetchStatusIO;
    connection->request = request;
    connection->fd = -1;

    status = OGCoreFetchConnect(connection);
    if (status == OGCoreFetchStatusOK && !request->cleartext)
        status = OGCoreFetchHandshake(connection);
    if (status == OGCoreFetchStatusOK)
    {
        requestText = OGCoreFetchCreateRequestText(request);
        status = requestText != NULL ? OGCoreFetchWrite(connection, requestText, strlen(requestText)) : OGCoreFetchStatusIO;
        free(requestText);
    }
    if (status == OGCoreFetchStatusOK && request->body != NULL)
        status = OGCoreFetchWrite(connection, (const char *)request->body, request->bodyLength);
    if (status == OGCoreFetchStatusOK)
        status = OGCoreFetchReadHead(connection, head, &chunked);
    if (status == OGCoreFetchStatusOK && (head->statusCode == 200 ||
        (request->receivesEveryBody && head->statusCode > 200 && head->statusCode != 204 && head->statusCode != 304)))
    {
        if (chunked)
            status = OGCoreFetchReadChunked(connection);
        else if (head->contentLength >= 0)
        {
            if (request->maximumBodyLength != 0 && (uint64_t)head->contentLength > request->maximumBodyLength)
                status = OGCoreFetchStatusTooLarge;
            else
                status = OGCoreFetchReadExactly(connection, (uint64_t)head->contentLength, head->contentLength);
        }
        else
            status = OGCoreFetchReadUntilClose(connection);
    }

    if (connection->ssl != NULL)
        SSL_free(connection->ssl);
    if (connection->fd >= 0)
        close(connection->fd);
    free(connection);
    ERR_clear_error();
    return status;
}
