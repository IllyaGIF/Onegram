#pragma once

#include "base/compiler.h"

#include <netinet/in.h>
#include <sys/socket.h>

namespace mh::platform {

class SocketAddress {
public:
    SocketAddress() = default;

    static bool fromSockaddr(const sockaddr* address, usize length, SocketAddress& result);

    const sockaddr* native() const { return &m_storage.generic; }
    socklen_t nativeLength() const;
    int family() const { return m_storage.generic.sa_family; }
    bool isIpv6() const { return family() == AF_INET6; }
    u16 port() const;
    void setPort(u16 port);
    usize format(char* output, usize capacity) const;

private:
    union Storage {
        sockaddr generic;
        sockaddr_in v4;
        sockaddr_in6 v6;
    };

    Storage m_storage {};
};

enum class IoStatus : u8 {
    Done,
    WouldBlock,
    Closed,
    Failed,
};

struct IoResult {
    IoStatus status;
    usize bytes;
    int error;
};

class TcpSocket {
public:
    TcpSocket() = default;
    ~TcpSocket();

    TcpSocket(const TcpSocket&) = delete;
    TcpSocket& operator=(const TcpSocket&) = delete;

    TcpSocket(TcpSocket&& other) noexcept
        : m_descriptor(other.m_descriptor)
    {
        other.m_descriptor = -1;
    }

    TcpSocket& operator=(TcpSocket&& other) noexcept;

    int beginConnect(const SocketAddress& address);
    int finishConnect();

    IoResult read(void* buffer, usize capacity);
    IoResult write(const void* data, usize length);

    void close();
    bool isOpen() const { return m_descriptor >= 0; }
    int descriptor() const { return m_descriptor; }

private:
    int m_descriptor { -1 };
};

bool setNonBlocking(int descriptor);

}
