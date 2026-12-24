#include "Ios6TurnSocket.h"

#include <algorithm>
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>
#ifdef __APPLE__
#include <mach/mach_time.h>
#else
#include <time.h>
#endif

namespace tgcalls {
namespace {

class SocketLock {
public:
    explicit SocketLock(pthread_mutex_t &mutex) : _mutex(mutex) { pthread_mutex_lock(&_mutex); }
    ~SocketLock() { pthread_mutex_unlock(&_mutex); }
private:
    pthread_mutex_t &_mutex;
};

static double NowMs() {
#ifdef __APPLE__
    mach_timebase_info_data_t scale;
    mach_timebase_info(&scale);
    return static_cast<double>(mach_absolute_time()) * scale.numer / scale.denom / 1000000.0;
#else
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return static_cast<double>(now.tv_sec) * 1000.0 + now.tv_nsec / 1000000.0;
#endif
}

static bool WaitForSocket(int fd, short events, double deadline) {
    for (;;) {
        const double remaining = deadline - NowMs();
        if (remaining <= 0.0) {
            errno = EAGAIN;
            return false;
        }
        struct pollfd item;
        item.fd = fd;
        item.events = events;
        item.revents = 0;
        const int ready = poll(&item, 1, static_cast<int>(remaining) + 1);
        if (ready > 0) {
            if (item.revents & POLLNVAL) {
                errno = EBADF;
                return false;
            }
            return true;
        }
        if (ready == 0) {
            errno = EAGAIN;
            return false;
        }
        if (errno != EINTR)
            return false;
    }
}

#ifdef MSG_NOSIGNAL
const int kSendFlags = MSG_NOSIGNAL;
#else
const int kSendFlags = 0;
#endif

const double kProxyHandshakeTimeoutMs = 10000.0;
const uint8_t kSocksVersion = 5;
const uint8_t kSocksCommandConnect = 1;
const uint8_t kSocksCommandUdpAssociate = 3;
const uint8_t kSocksAddressIPv4 = 1;
const uint8_t kSocksAddressDomain = 3;
const uint8_t kSocksAddressIPv6 = 4;
const size_t kSocksMaxDatagramHeader = 262;

static bool PrepareDescriptor(int fd, std::string *error) {
    const int flags = fcntl(fd, F_GETFL, 0);
    if (flags < 0 || fcntl(fd, F_SETFL, flags | O_NONBLOCK) != 0) {
        if (error != NULL) *error = strerror(errno);
        return false;
    }
#ifdef SO_NOSIGPIPE
    const int enabled = 1;
    if (setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, sizeof(enabled)) != 0) {
        if (error != NULL) *error = strerror(errno);
        return false;
    }
#endif
    return true;
}

static int ConnectDescriptor(const std::string &host, uint16_t port, bool tcp, std::string *error) {
    char service[16];
    snprintf(service, sizeof(service), "%u", static_cast<unsigned int>(port));
    struct addrinfo hints;
    memset(&hints, 0, sizeof(hints));
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = tcp ? SOCK_STREAM : SOCK_DGRAM;
    hints.ai_protocol = tcp ? IPPROTO_TCP : IPPROTO_UDP;
    struct addrinfo *addresses = NULL;
    const int resolved = getaddrinfo(host.c_str(), service, &hints, &addresses);
    if (resolved != 0) {
        if (error != NULL) *error = gai_strerror(resolved);
        return -1;
    }
    int fd = -1;
    for (struct addrinfo *address = addresses; address != NULL; address = address->ai_next) {
        fd = socket(address->ai_family, address->ai_socktype, address->ai_protocol);
        if (fd < 0) {
            if (error != NULL) *error = strerror(errno);
            continue;
        }
        if (!PrepareDescriptor(fd, error)) {
            close(fd);
            fd = -1;
            continue;
        }
        int connected = ::connect(fd, address->ai_addr, address->ai_addrlen);
        if (connected != 0 && (errno == EINPROGRESS || errno == EINTR)) {
            if (WaitForSocket(fd, POLLOUT, NowMs() + 3000.0)) {
                int socketError = 0;
                socklen_t length = sizeof(socketError);
                if (getsockopt(fd, SOL_SOCKET, SO_ERROR, &socketError, &length) == 0) {
                    connected = socketError == 0 ? 0 : -1;
                    if (socketError != 0) errno = socketError;
                }
            }
        }
        if (connected == 0) {
            if (tcp) {
                const int enabled = 1;
                setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &enabled, sizeof(enabled));
            }
            break;
        }
        if (error != NULL) *error = strerror(errno);
        close(fd);
        fd = -1;
    }
    freeaddrinfo(addresses);
    return fd;
}

static bool SendAll(int fd, const uint8_t *bytes, size_t size, double deadline) {
    size_t offset = 0;
    while (offset < size) {
        const ssize_t sent = send(fd, bytes + offset, size - offset, kSendFlags);
        if (sent > 0) {
            offset += static_cast<size_t>(sent);
            continue;
        }
        if (sent < 0 && errno == EINTR) continue;
        if (sent < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
            if (WaitForSocket(fd, POLLOUT, deadline)) continue;
            return false;
        }
        if (sent == 0) errno = EPIPE;
        return false;
    }
    return true;
}

static bool ReceiveAll(int fd, uint8_t *bytes, size_t size, double deadline) {
    size_t offset = 0;
    while (offset < size) {
        const ssize_t received = recv(fd, bytes + offset, size - offset, 0);
        if (received > 0) {
            offset += static_cast<size_t>(received);
            continue;
        }
        if (received < 0 && errno == EINTR) continue;
        if (received < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
            if (WaitForSocket(fd, POLLIN, deadline)) continue;
            return false;
        }
        if (received == 0) errno = ECONNRESET;
        return false;
    }
    return true;
}

static bool AppendSocksAddress(std::vector<uint8_t> &out, const std::string &host, uint16_t port) {
    struct in_addr ipv4;
    struct in6_addr ipv6;
    if (inet_pton(AF_INET, host.c_str(), &ipv4) == 1) {
        out.push_back(kSocksAddressIPv4);
        const uint8_t *bytes = reinterpret_cast<const uint8_t *>(&ipv4);
        out.insert(out.end(), bytes, bytes + sizeof(ipv4));
    } else if (inet_pton(AF_INET6, host.c_str(), &ipv6) == 1) {
        out.push_back(kSocksAddressIPv6);
        const uint8_t *bytes = reinterpret_cast<const uint8_t *>(&ipv6);
        out.insert(out.end(), bytes, bytes + sizeof(ipv6));
    } else {
        if (host.empty() || host.size() > 255) return false;
        out.push_back(kSocksAddressDomain);
        out.push_back(static_cast<uint8_t>(host.size()));
        out.insert(out.end(), host.begin(), host.end());
    }
    out.push_back(static_cast<uint8_t>(port >> 8));
    out.push_back(static_cast<uint8_t>(port & 255));
    return true;
}

static size_t SocksAddressSize(const uint8_t *bytes, size_t size) {
    if (size < 1) return 0;
    switch (bytes[0]) {
        case kSocksAddressIPv4:
            return size >= 7 ? 7 : 0;
        case kSocksAddressIPv6:
            return size >= 19 ? 19 : 0;
        case kSocksAddressDomain:
            return size >= 2 && bytes[1] != 0 && size >= 4 + static_cast<size_t>(bytes[1]) ? 4 + static_cast<size_t>(bytes[1]) : 0;
        default:
            return 0;
    }
}

static const char *SocksReplyText(uint8_t code) {
    switch (code) {
        case 1: return "SOCKS5 general failure";
        case 2: return "SOCKS5 connection not allowed";
        case 3: return "SOCKS5 network unreachable";
        case 4: return "SOCKS5 host unreachable";
        case 5: return "SOCKS5 connection refused";
        case 6: return "SOCKS5 TTL expired";
        case 7: return "SOCKS5 command not supported";
        case 8: return "SOCKS5 address type not supported";
        default: return "SOCKS5 request failed";
    }
}

static bool SocksNegotiate(int fd, const Proxy &proxy, uint8_t command, const std::vector<uint8_t> &address, struct sockaddr_storage *bound, socklen_t *boundLength, std::string *error) {
    const double deadline = NowMs() + kProxyHandshakeTimeoutMs;
    const bool authenticate = !proxy.login.empty() || !proxy.password.empty();
    if (proxy.login.size() > 255 || proxy.password.size() > 255) {
        if (error != NULL) *error = "SOCKS5 credentials are too long";
        return false;
    }
    std::vector<uint8_t> greeting;
    greeting.push_back(kSocksVersion);
    greeting.push_back(authenticate ? 2 : 1);
    greeting.push_back(0);
    if (authenticate) greeting.push_back(2);
    uint8_t reply[4];
    if (!SendAll(fd, greeting.data(), greeting.size(), deadline) || !ReceiveAll(fd, reply, 2, deadline)) {
        if (error != NULL) *error = strerror(errno);
        return false;
    }
    if (reply[0] != kSocksVersion || (reply[1] != 0 && !(authenticate && reply[1] == 2))) {
        if (error != NULL) *error = "SOCKS5 proxy rejected authentication methods";
        return false;
    }
    if (reply[1] == 2) {
        std::vector<uint8_t> credentials;
        credentials.push_back(1);
        credentials.push_back(static_cast<uint8_t>(proxy.login.size()));
        credentials.insert(credentials.end(), proxy.login.begin(), proxy.login.end());
        credentials.push_back(static_cast<uint8_t>(proxy.password.size()));
        credentials.insert(credentials.end(), proxy.password.begin(), proxy.password.end());
        if (!SendAll(fd, credentials.data(), credentials.size(), deadline) || !ReceiveAll(fd, reply, 2, deadline)) {
            if (error != NULL) *error = strerror(errno);
            return false;
        }
        if (reply[1] != 0) {
            if (error != NULL) *error = "SOCKS5 authentication failed";
            return false;
        }
    }
    std::vector<uint8_t> request;
    request.push_back(kSocksVersion);
    request.push_back(command);
    request.push_back(0);
    request.insert(request.end(), address.begin(), address.end());
    if (!SendAll(fd, request.data(), request.size(), deadline) || !ReceiveAll(fd, reply, 4, deadline)) {
        if (error != NULL) *error = strerror(errno);
        return false;
    }
    if (reply[0] != kSocksVersion || reply[1] != 0) {
        if (error != NULL) *error = reply[0] == kSocksVersion ? SocksReplyText(reply[1]) : "SOCKS5 proxy sent an invalid reply";
        return false;
    }
    uint8_t boundAddress[16];
    size_t boundAddressSize = 0;
    if (reply[3] == kSocksAddressIPv4) {
        boundAddressSize = 4;
    } else if (reply[3] == kSocksAddressIPv6) {
        boundAddressSize = 16;
    } else if (reply[3] == kSocksAddressDomain) {
        uint8_t nameLength = 0;
        uint8_t name[255];
        if (!ReceiveAll(fd, &nameLength, 1, deadline) || !ReceiveAll(fd, name, nameLength, deadline)) {
            if (error != NULL) *error = strerror(errno);
            return false;
        }
    } else {
        if (error != NULL) *error = "SOCKS5 proxy sent an invalid address";
        return false;
    }
    uint8_t boundPort[2];
    if (!ReceiveAll(fd, boundAddress, boundAddressSize, deadline) || !ReceiveAll(fd, boundPort, 2, deadline)) {
        if (error != NULL) *error = strerror(errno);
        return false;
    }
    if (bound == NULL) {
        return true;
    }
    if (boundAddressSize == 0) {
        if (error != NULL) *error = "SOCKS5 relay address is not numeric";
        return false;
    }
    struct sockaddr_storage peer;
    socklen_t peerLength = sizeof(peer);
    memset(&peer, 0, sizeof(peer));
    if (getpeername(fd, reinterpret_cast<struct sockaddr *>(&peer), &peerLength) != 0) {
        if (error != NULL) *error = strerror(errno);
        return false;
    }
    static const uint8_t unspecified[16] = {0};
    const bool usePeer = memcmp(boundAddress, unspecified, boundAddressSize) == 0;
    memset(bound, 0, sizeof(*bound));
    if (usePeer) {
        memcpy(bound, &peer, peerLength);
        *boundLength = peerLength;
    } else if (boundAddressSize == 4) {
        struct sockaddr_in *ipv4 = reinterpret_cast<struct sockaddr_in *>(bound);
        ipv4->sin_family = AF_INET;
        memcpy(&ipv4->sin_addr, boundAddress, 4);
        *boundLength = sizeof(*ipv4);
    } else {
        struct sockaddr_in6 *ipv6 = reinterpret_cast<struct sockaddr_in6 *>(bound);
        ipv6->sin6_family = AF_INET6;
        memcpy(&ipv6->sin6_addr, boundAddress, 16);
        *boundLength = sizeof(*ipv6);
    }
#ifdef __APPLE__
    reinterpret_cast<struct sockaddr *>(bound)->sa_len = static_cast<uint8_t>(*boundLength);
#endif
    const uint16_t port = static_cast<uint16_t>((boundPort[0] << 8) | boundPort[1]);
    if (bound->ss_family == AF_INET) {
        reinterpret_cast<struct sockaddr_in *>(bound)->sin_port = htons(port);
    } else if (bound->ss_family == AF_INET6) {
        reinterpret_cast<struct sockaddr_in6 *>(bound)->sin6_port = htons(port);
    } else {
        if (error != NULL) *error = "SOCKS5 relay address family is not supported";
        return false;
    }
    return true;
}

}

Ios6TurnSocket::Ios6TurnSocket(int fd, bool tcp, Framing framing) : _fd(fd), _controlFd(-1), _tcp(tcp), _framing(framing) {
    pthread_mutex_init(&_sendMutex, NULL);
    pthread_mutex_init(&_receiveMutex, NULL);
}

Ios6TurnSocket::Ios6TurnSocket(int fd, int controlFd, const std::vector<uint8_t> &datagramHeader) : _fd(fd), _controlFd(controlFd), _tcp(false), _framing(FramingStun), _datagramHeader(datagramHeader) {
    pthread_mutex_init(&_sendMutex, NULL);
    pthread_mutex_init(&_receiveMutex, NULL);
}

Ios6TurnSocket::~Ios6TurnSocket() {
    stop();
    close(_fd);
    if (_controlFd >= 0) close(_controlFd);
    pthread_mutex_destroy(&_sendMutex);
    pthread_mutex_destroy(&_receiveMutex);
}

std::shared_ptr<Ios6TurnSocket> Ios6TurnSocket::adopt(int fd, bool tcp, std::string *error, Framing framing) {
    if (fd < 0) {
        if (error != NULL) *error = "TURN socket is not open";
        return std::shared_ptr<Ios6TurnSocket>();
    }
    if (!PrepareDescriptor(fd, error)) {
        close(fd);
        return std::shared_ptr<Ios6TurnSocket>();
    }
    return std::shared_ptr<Ios6TurnSocket>(new Ios6TurnSocket(fd, tcp, framing));
}

std::shared_ptr<Ios6TurnSocket> Ios6TurnSocket::connect(const std::string &host, uint16_t port, bool tcp, std::string *error, Framing framing, const Proxy *proxy) {
    std::string failure;
    std::shared_ptr<Ios6TurnSocket> connection;
    if (proxy != NULL && !proxy->host.empty() && proxy->port != 0) {
        connection = connectThroughProxy(*proxy, host, port, tcp, framing, &failure);
    } else {
        const int fd = ConnectDescriptor(host, port, tcp, &failure);
        if (fd >= 0) connection.reset(new Ios6TurnSocket(fd, tcp, framing));
    }
    if (error != NULL) *error = connection ? std::string() : failure;
    return connection;
}

std::shared_ptr<Ios6TurnSocket> Ios6TurnSocket::connectThroughProxy(const Proxy &proxy, const std::string &host, uint16_t port, bool tcp, Framing framing, std::string *error) {
    std::vector<uint8_t> target;
    if (!AppendSocksAddress(target, host, port)) {
        if (error != NULL) *error = "SOCKS5 target address is invalid";
        return std::shared_ptr<Ios6TurnSocket>();
    }
    const int controlFd = ConnectDescriptor(proxy.host, proxy.port, true, error);
    if (controlFd < 0) {
        return std::shared_ptr<Ios6TurnSocket>();
    }
    if (tcp) {
        if (!SocksNegotiate(controlFd, proxy, kSocksCommandConnect, target, NULL, NULL, error)) {
            close(controlFd);
            return std::shared_ptr<Ios6TurnSocket>();
        }
        return std::shared_ptr<Ios6TurnSocket>(new Ios6TurnSocket(controlFd, true, framing));
    }
    std::vector<uint8_t> unspecified;
    AppendSocksAddress(unspecified, "0.0.0.0", 0);
    struct sockaddr_storage relay;
    socklen_t relayLength = 0;
    if (!SocksNegotiate(controlFd, proxy, kSocksCommandUdpAssociate, unspecified, &relay, &relayLength, error)) {
        close(controlFd);
        return std::shared_ptr<Ios6TurnSocket>();
    }
    const int fd = socket(relay.ss_family, SOCK_DGRAM, IPPROTO_UDP);
    if (fd < 0) {
        if (error != NULL) *error = strerror(errno);
        close(controlFd);
        return std::shared_ptr<Ios6TurnSocket>();
    }
    std::string prepareError;
    if (!PrepareDescriptor(fd, &prepareError) || ::connect(fd, reinterpret_cast<const struct sockaddr *>(&relay), relayLength) != 0) {
        if (error != NULL) *error = prepareError.empty() ? strerror(errno) : prepareError;
        close(fd);
        close(controlFd);
        return std::shared_ptr<Ios6TurnSocket>();
    }
    std::vector<uint8_t> header(3, 0);
    header.insert(header.end(), target.begin(), target.end());
    return std::shared_ptr<Ios6TurnSocket>(new Ios6TurnSocket(fd, controlFd, header));
}

int Ios6TurnSocket::descriptor() const { return _fd; }
bool Ios6TurnSocket::isTcp() const { return _tcp; }
void Ios6TurnSocket::stop() {
    shutdown(_fd, SHUT_RDWR);
    if (_controlFd >= 0) shutdown(_controlFd, SHUT_RDWR);
}

ssize_t Ios6TurnSocket::sendPacket(const void *data, size_t size) {
    SocketLock lock(_sendMutex);
    const uint8_t *bytes = static_cast<const uint8_t *>(data);
    const size_t payloadSize = size;
    std::vector<uint8_t> framed;
    if (_tcp && _framing == FramingReflector) {
        if (size > 65536 || (size != 0 && bytes == NULL)) {
            errno = EMSGSIZE;
            return -1;
        }
        if (!_sentPrologue) framed.assign(4, 0xee);
        for (unsigned int i = 0; i < 4; ++i) framed.push_back(static_cast<uint8_t>(size >> (i * 8)));
        if (size != 0) framed.insert(framed.end(), bytes, bytes + size);
        bytes = &framed[0];
        size = framed.size();
    } else if (_tcp && _framing == FramingRfc4571) {
        if (size > 65535 || size == 0 || bytes == NULL) {
            errno = EMSGSIZE;
            return -1;
        }
        framed.push_back(static_cast<uint8_t>(size >> 8));
        framed.push_back(static_cast<uint8_t>(size & 255));
        framed.insert(framed.end(), bytes, bytes + size);
        bytes = &framed[0];
        size = framed.size();
    } else if (!_datagramHeader.empty()) {
        if (size > 65507 - _datagramHeader.size() || (size != 0 && bytes == NULL)) {
            errno = EMSGSIZE;
            return -1;
        }
        framed = _datagramHeader;
        if (size != 0) framed.insert(framed.end(), bytes, bytes + size);
        bytes = &framed[0];
        size = framed.size();
    }
    const double deadline = NowMs() + 3000.0;
    size_t offset = 0;
    do {
#ifdef MSG_NOSIGNAL
        const int flags = MSG_NOSIGNAL;
#else
        const int flags = 0;
#endif
        const ssize_t sent = send(_fd, bytes == NULL ? NULL : bytes + offset, size - offset, flags);
        if (sent < 0 && errno == EINTR) continue;
        if (sent < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
            if (WaitForSocket(_fd, POLLOUT, deadline)) continue;
        } else if (sent > 0 || (sent == 0 && size == 0)) {
            if (!_tcp) return sent == static_cast<ssize_t>(size) ? static_cast<ssize_t>(payloadSize) : sent;
            offset += static_cast<size_t>(sent);
            if (offset == size) {
                _sentPrologue = true;
                return static_cast<ssize_t>(payloadSize);
            }
            if (NowMs() < deadline) continue;
            errno = EAGAIN;
        } else if (sent == 0) {
            errno = EPIPE;
        }
        const int failure = errno;
        if (_tcp && offset != 0) stop();
        errno = failure;
        return -1;
    } while (true);
}

ssize_t Ios6TurnSocket::receivePacket(void *data, size_t capacity, int timeoutMs) {
    SocketLock lock(_receiveMutex);
    const double deadline = NowMs() + std::max(0, timeoutMs);
    if (!_datagramHeader.empty()) {
        return receiveProxiedDatagram(data, capacity, deadline);
    }
    size_t expected = _framing == FramingRfc4571 ? 2 : 4;
    for (;;) {
        if (_tcp && _framing == FramingRfc4571 && _pending.size() >= 2) {
            expected = 2 + ((static_cast<size_t>(_pending[0]) << 8) | _pending[1]);
            if (expected == 2) {
                _pending.clear();
                expected = 2;
                continue;
            }
            if (_pending.size() == expected) {
                const size_t payloadSize = expected - 2;
                if (payloadSize > capacity) {
                    _pending.clear();
                    errno = EMSGSIZE;
                    return -1;
                }
                memcpy(data, &_pending[2], payloadSize);
                _pending.clear();
                return static_cast<ssize_t>(payloadSize);
            }
        } else if (_tcp && _pending.size() >= 4) {
            const size_t length = (static_cast<size_t>(_pending[2]) << 8) | _pending[3];
            const uint8_t kind = _pending[0] & 0xc0;
            if (_framing == FramingReflector) {
                const uint32_t payloadSize = static_cast<uint32_t>(_pending[0]) | (static_cast<uint32_t>(_pending[1]) << 8) | (static_cast<uint32_t>(_pending[2]) << 16) | (static_cast<uint32_t>(_pending[3]) << 24);
                if (payloadSize > 65536) {
                    stop();
                    errno = EMSGSIZE;
                    return -1;
                }
                expected = 4 + payloadSize;
            } else if (kind == 0) {
                if ((length & 3) != 0) {
                    stop();
                    errno = EPROTO;
                    return -1;
                }
                expected = 20 + length;
            } else if (kind == 0x40) {
                expected = 4 + ((length + 3) & ~static_cast<size_t>(3));
            } else {
                stop();
                errno = EPROTO;
                return -1;
            }
            if (_pending.size() == expected) {
                const size_t headerSize = _framing == FramingReflector ? 4 : 0;
                const size_t payloadSize = expected - headerSize;
                if (payloadSize > capacity) {
                    _pending.clear();
                    errno = EMSGSIZE;
                    return -1;
                }
                memcpy(data, _pending.data() + headerSize, payloadSize);
                _pending.clear();
                return static_cast<ssize_t>(payloadSize);
            }
        }
        uint8_t buffer[4096];
        void *target = _tcp ? buffer : data;
        const size_t size = _tcp ? std::min(sizeof(buffer), expected - _pending.size()) : capacity;
        const ssize_t received = recv(_fd, target, size, 0);
        if (received < 0 && errno == EINTR) continue;
        if (received < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
            if (WaitForSocket(_fd, POLLIN, deadline)) continue;
            return -1;
        }
        if (!_tcp || received < 0) return received;
        if (received == 0) {
            errno = ECONNRESET;
            return -1;
        }
        _pending.insert(_pending.end(), buffer, buffer + received);
        if (_pending.size() < expected && NowMs() >= deadline) {
            errno = EAGAIN;
            return -1;
        }
    }
}

ssize_t Ios6TurnSocket::receiveProxiedDatagram(void *data, size_t capacity, double deadline) {
    const size_t expectedAddressSize = SocksAddressSize(&_datagramHeader[3], _datagramHeader.size() - 3);
    const bool matchAddress = _datagramHeader[3] != kSocksAddressDomain;
    std::vector<uint8_t> &datagram = _pending;
    datagram.resize(capacity + kSocksMaxDatagramHeader);
    for (;;) {
        const ssize_t received = recv(_fd, &datagram[0], datagram.size(), 0);
        if (received < 0 && errno == EINTR) continue;
        if (received < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
            if (WaitForSocket(_fd, POLLIN, deadline)) continue;
            return -1;
        }
        if (received < 0) return received;
        const size_t size = static_cast<size_t>(received);
        if (size < 4 || datagram[0] != 0 || datagram[1] != 0 || datagram[2] != 0) continue;
        const size_t addressSize = SocksAddressSize(&datagram[3], size - 3);
        if (addressSize == 0) continue;
        if (matchAddress && (addressSize != expectedAddressSize || memcmp(&datagram[3], &_datagramHeader[3], addressSize) != 0)) continue;
        const size_t headerSize = 3 + addressSize;
        const size_t payloadSize = std::min(size - headerSize, capacity);
        if (payloadSize != 0) memcpy(data, &datagram[headerSize], payloadSize);
        return static_cast<ssize_t>(payloadSize);
    }
}

}
