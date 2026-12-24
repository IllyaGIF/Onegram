#include "OGCoreSOCKS.h"
#include "OGCoreSocket.h"
#include <arpa/inet.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>
#include <stdio.h>

static int readBytes(const OGCoreSOCKSIO *io, uint8_t *bytes, size_t size)
{
    size_t offset = 0;
    while (offset < size) {
        ssize_t count = io->read(io->context, bytes + offset, size - offset);
        if (count > 0) offset += (size_t)count;
        else if (count < 0 && errno == EINTR) continue;
        else return 0;
    }
    return 1;
}

static int writeBytes(const OGCoreSOCKSIO *io, const uint8_t *bytes, size_t size)
{
    size_t offset = 0;
    while (offset < size) {
        ssize_t count = io->write(io->context, bytes + offset, size - offset);
        if (count > 0) offset += (size_t)count;
        else if (count < 0 && errno == EINTR) continue;
        else return 0;
    }
    return 1;
}

static int rejectRequest(const OGCoreSOCKSIO *io, uint8_t code)
{
    uint8_t reply[10] = {5, code, 0, 1, 0, 0, 0, 0, 0, 0};
    writeBytes(io, reply, sizeof(reply));
    return 0;
}

static int readRequestAfterVersion(const OGCoreSOCKSIO *io, uint8_t version, OGCoreSOCKSRequest *request)
{
    if (!io || !io->read || !io->write || !request || version != 5) return 0;
    uint8_t bytes[512];
    memset(request, 0, sizeof(*request));
    if (!readBytes(io, bytes, 1) || !bytes[0]) return 0;
    size_t methods = bytes[0];
    if (!readBytes(io, bytes, methods)) return 0;
    int noAuthentication = 0;
    for (size_t i = 0; i < methods; i++) if (bytes[i] == 0) noAuthentication = 1;
    uint8_t reply[2] = {5, noAuthentication ? 0 : 255};
    if (!writeBytes(io, reply, sizeof(reply)) || !noAuthentication) return 0;
    if (!readBytes(io, bytes, 4)) return 0;
    if (bytes[0] != 5 || bytes[2] != 0) return rejectRequest(io, OGCoreSOCKSReplyGeneralFailure);
    if (bytes[1] != OGCoreSOCKSCommandConnect && bytes[1] != OGCoreSOCKSCommandUDPAssociate) return rejectRequest(io, OGCoreSOCKSReplyCommandNotSupported);
    request->command = bytes[1];
    if (bytes[3] == 1) {
        if (!readBytes(io, bytes, 6)) return 0;
        snprintf(request->host, sizeof(request->host), "%u.%u.%u.%u", bytes[0], bytes[1], bytes[2], bytes[3]);
        request->port = ((uint16_t)bytes[4] << 8) | bytes[5];
    } else if (bytes[3] == 3) {
        if (!readBytes(io, bytes, 1) || !bytes[0]) return rejectRequest(io, 8);
        size_t length = bytes[0];
        if (!readBytes(io, bytes, length + 2)) return 0;
        if (memchr(bytes, 0, length)) return rejectRequest(io, 8);
        memcpy(request->host, bytes, length);
        request->port = ((uint16_t)bytes[length] << 8) | bytes[length + 1];
    } else if (bytes[3] == 4) {
        if (!readBytes(io, bytes, 18)) return 0;
        if (!inet_ntop(AF_INET6, bytes, request->host, sizeof(request->host))) return rejectRequest(io, 8);
        request->port = ((uint16_t)bytes[16] << 8) | bytes[17];
    } else return rejectRequest(io, 8);
    if (!request->port && request->command == OGCoreSOCKSCommandConnect) return rejectRequest(io, OGCoreSOCKSReplyGeneralFailure);
    return 1;
}

int OGCoreReadSOCKSRequestWithIO(const OGCoreSOCKSIO *io, OGCoreSOCKSRequest *request)
{
    if (!io || !io->read || !io->write || !request) return 0;
    uint8_t version;
    if (!readBytes(io, &version, 1)) return 0;
    return readRequestAfterVersion(io, version, request);
}

static ssize_t socketRead(void *context, void *bytes, size_t size)
{
    return read(*(int *)context, bytes, size);
}

static ssize_t socketWrite(void *context, const void *bytes, size_t size)
{
    return OGCoreSocketSend(*(int *)context, bytes, size);
}

int OGCoreReadSOCKSRequest(int fd, OGCoreSOCKSRequest *request)
{
    OGCoreSOCKSIO io = {&fd, socketRead, socketWrite};
    return OGCoreReadSOCKSRequestWithIO(&io, request);
}

int OGCoreReadSOCKSRequestAfterVersion(int fd, uint8_t version, OGCoreSOCKSRequest *request)
{
    OGCoreSOCKSIO io = {&fd, socketRead, socketWrite};
    return readRequestAfterVersion(&io, version, request);
}

void OGCoreRejectSOCKSRequest(int fd, uint8_t code)
{
    OGCoreSOCKSIO io = {&fd, socketRead, socketWrite};
    rejectRequest(&io, code);
}

int OGCoreSendSOCKSReply(int fd, uint8_t code, uint16_t port)
{
    OGCoreSOCKSIO io = {&fd, socketRead, socketWrite};
    uint8_t reply[10] = {5, code, 0, 1, 127, 0, 0, 1, (uint8_t)(port >> 8), (uint8_t)port};
    return writeBytes(&io, reply, sizeof(reply));
}

int OGCoreOpenSOCKSDatagramSocket(uint16_t *port)
{
    struct sockaddr_in address;
    socklen_t length = sizeof(address);
    int size = 262144;
    int fd = socket(AF_INET, SOCK_DGRAM, 0);
    int flags = fd >= 0 ? fcntl(fd, F_GETFL, 0) : -1;
    memset(&address, 0, sizeof(address));
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    if (flags < 0 || fcntl(fd, F_SETFL, flags | O_NONBLOCK) != 0 || fcntl(fd, F_SETFD, FD_CLOEXEC) != 0 ||
        bind(fd, (struct sockaddr *)&address, sizeof(address)) != 0 ||
        getsockname(fd, (struct sockaddr *)&address, &length) != 0) {
        if (fd >= 0) close(fd);
        return -1;
    }
    setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &size, sizeof(size));
    setsockopt(fd, SOL_SOCKET, SO_SNDBUF, &size, sizeof(size));
    *port = ntohs(address.sin_port);
    return fd;
}

size_t OGCoreParseSOCKSDatagram(const uint8_t *bytes, size_t length, OGCoreSOCKSRequest *destination)
{
    size_t offset = 0;
    if (!bytes || !destination || length < 10 || bytes[0] || bytes[1] || bytes[2]) return 0;
    memset(destination, 0, sizeof(*destination));
    destination->command = OGCoreSOCKSCommandUDPAssociate;
    if (bytes[3] == 1) {
        snprintf(destination->host, sizeof(destination->host), "%u.%u.%u.%u", bytes[4], bytes[5], bytes[6], bytes[7]);
        offset = 8;
    } else if (bytes[3] == 3) {
        size_t nameLength = bytes[4];
        if (!nameLength || length < 7 + nameLength || memchr(bytes + 5, 0, nameLength)) return 0;
        memcpy(destination->host, bytes + 5, nameLength);
        offset = 5 + nameLength;
    } else if (bytes[3] == 4) {
        if (length < 22 || !inet_ntop(AF_INET6, bytes + 4, destination->host, sizeof(destination->host))) return 0;
        offset = 20;
    } else return 0;
    destination->port = (uint16_t)((bytes[offset] << 8) | bytes[offset + 1]);
    return destination->port ? offset + 2 : 0;
}

size_t OGCoreWriteSOCKSDatagramHeader(uint8_t *out, size_t capacity, const char *host, uint16_t port)
{
    size_t offset = 4;
    size_t hostLength = host ? strlen(host) : 0;
    if (!out || capacity < 10 || !hostLength) return 0;
    out[0] = 0;
    out[1] = 0;
    out[2] = 0;
    if (inet_pton(AF_INET, host, out + 4) == 1) {
        out[3] = 1;
        offset += 4;
    } else if (capacity >= 22 && inet_pton(AF_INET6, host, out + 4) == 1) {
        out[3] = 4;
        offset += 16;
    } else {
        if (hostLength > 255 || capacity < 7 + hostLength) return 0;
        out[3] = 3;
        out[4] = (uint8_t)hostLength;
        memcpy(out + 5, host, hostLength);
        offset += 1 + hostLength;
    }
    out[offset] = (uint8_t)(port >> 8);
    out[offset + 1] = (uint8_t)port;
    return offset + 2;
}
