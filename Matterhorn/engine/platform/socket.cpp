#include "platform/socket.h"

#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/tcp.h>
#include <string.h>
#include <unistd.h>

namespace mh::platform {

namespace {

#if defined(MSG_NOSIGNAL)
constexpr int kSendFlags = MSG_NOSIGNAL;
#else
constexpr int kSendFlags = 0;
#endif

void closeDescriptor(int descriptor)
{
    ::close(descriptor);
}

}

bool SocketAddress::fromSockaddr(const sockaddr* address, usize length, SocketAddress& result)
{
    if (address->sa_family == AF_INET && length >= sizeof(sockaddr_in)) {
        memcpy(&result.m_storage.v4, address, sizeof(sockaddr_in));
        return true;
    }
    if (address->sa_family == AF_INET6 && length >= sizeof(sockaddr_in6)) {
        memcpy(&result.m_storage.v6, address, sizeof(sockaddr_in6));
        return true;
    }
    return false;
}

socklen_t SocketAddress::nativeLength() const
{
    return isIpv6() ? sizeof(sockaddr_in6) : sizeof(sockaddr_in);
}

u16 SocketAddress::port() const
{
    return ntohs(isIpv6() ? m_storage.v6.sin6_port : m_storage.v4.sin_port);
}

void SocketAddress::setPort(u16 port)
{
    if (isIpv6())
        m_storage.v6.sin6_port = htons(port);
    else
        m_storage.v4.sin_port = htons(port);
}

usize SocketAddress::format(char* output, usize capacity) const
{
    if (!capacity)
        return 0;
    const void* raw = isIpv6() ? static_cast<const void*>(&m_storage.v6.sin6_addr) : static_cast<const void*>(&m_storage.v4.sin_addr);
    if (!inet_ntop(family(), raw, output, static_cast<socklen_t>(capacity))) {
        output[0] = '\0';
        return 0;
    }
    return strlen(output);
}

bool setNonBlocking(int descriptor)
{
    int flags = fcntl(descriptor, F_GETFL, 0);
    if (flags < 0)
        return false;
    return fcntl(descriptor, F_SETFL, flags | O_NONBLOCK) == 0;
}

TcpSocket::~TcpSocket()
{
    close();
}

TcpSocket& TcpSocket::operator=(TcpSocket&& other) noexcept
{
    if (this != &other) {
        close();
        m_descriptor = other.m_descriptor;
        other.m_descriptor = -1;
    }
    return *this;
}

int TcpSocket::beginConnect(const SocketAddress& address)
{
    close();
    int descriptor = socket(address.family(), SOCK_STREAM, IPPROTO_TCP);
    if (descriptor < 0)
        return errno;
    if (!setNonBlocking(descriptor)) {
        int error = errno;
        closeDescriptor(descriptor);
        return error;
    }
    fcntl(descriptor, F_SETFD, FD_CLOEXEC);
    int enabled = 1;
    setsockopt(descriptor, IPPROTO_TCP, TCP_NODELAY, &enabled, sizeof(enabled));
#if defined(SO_NOSIGPIPE)
    setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &enabled, sizeof(enabled));
#endif
    int result;
    do {
        result = ::connect(descriptor, address.native(), address.nativeLength());
    } while (result < 0 && errno == EINTR);
    if (result < 0 && errno != EINPROGRESS) {
        int error = errno;
        closeDescriptor(descriptor);
        return error;
    }
    m_descriptor = descriptor;
    return 0;
}

int TcpSocket::finishConnect()
{
    int error = 0;
    socklen_t length = sizeof(error);
    if (getsockopt(m_descriptor, SOL_SOCKET, SO_ERROR, &error, &length) < 0)
        return errno;
    return error;
}

IoResult TcpSocket::read(void* buffer, usize capacity)
{
    while (true) {
        ssize_t got = ::recv(m_descriptor, buffer, capacity, 0);
        if (got > 0)
            return IoResult { IoStatus::Done, static_cast<usize>(got), 0 };
        if (got == 0)
            return IoResult { IoStatus::Closed, 0, 0 };
        if (errno == EINTR)
            continue;
        if (errno == EAGAIN || errno == EWOULDBLOCK)
            return IoResult { IoStatus::WouldBlock, 0, 0 };
        return IoResult { IoStatus::Failed, 0, errno };
    }
}

IoResult TcpSocket::write(const void* data, usize length)
{
    while (true) {
        ssize_t sent = ::send(m_descriptor, data, length, kSendFlags);
        if (sent >= 0)
            return IoResult { IoStatus::Done, static_cast<usize>(sent), 0 };
        if (errno == EINTR)
            continue;
        if (errno == EAGAIN || errno == EWOULDBLOCK)
            return IoResult { IoStatus::WouldBlock, 0, 0 };
        if (errno == EPIPE || errno == ECONNRESET)
            return IoResult { IoStatus::Closed, 0, errno };
        return IoResult { IoStatus::Failed, 0, errno };
    }
}

void TcpSocket::close()
{
    if (m_descriptor >= 0) {
        closeDescriptor(m_descriptor);
        m_descriptor = -1;
    }
}

}
