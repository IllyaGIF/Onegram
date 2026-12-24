#include "Ios6DataChannel.h"

#include "Ios6DtlsCertificate.h"
#include "Ios6DtlsTransport.h"
#include "group/Ios6GroupSctp.h"
#include "group/Ios6GroupStun.h"
#include "rtp/RtpTime.h"

#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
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

#include <string>
#include <vector>

using tgcalls::Ios6DtlsCertificate;
using tgcalls::Ios6DtlsTransport;
using tgcalls::group::Ios6GroupSctp;
using tgcalls::group::StunMessage;
using tgcalls::group::StunTransactionId;

namespace {

const uint32_t kHostPriority = 2130706431U;
const uint32_t kServerReflexivePriority = 1694498815U;
const uint32_t kPeerReflexivePriority = 1862270975U;
const int64_t kCheckIntervalMicros = 200000;
const int64_t kSlowCheckIntervalMicros = 1000000;
const int kFastChecks = 25;
const int64_t kKeepaliveMicros = 2000000;
const int64_t kGatherRetryMicros = 500000;
const int64_t kGatherSettleMicros = 300000;
const size_t kQueuedChunkLimit = 48;
const size_t kInboundLimit = 4 << 20;
const size_t kMessageLimit = 16384;
const size_t kDatagramLimit = 4096;
const int kTickMilliseconds = 20;

#ifdef MSG_NOSIGNAL
const int kSendFlags = MSG_NOSIGNAL;
#else
const int kSendFlags = 0;
#endif

enum ChannelState {
    ChannelConnecting = 0,
    ChannelOpen = 1,
    ChannelFailed = -1
};

struct Remote {
    sockaddr_storage address;
    StunTransactionId transaction;
    int64_t nextCheck;
    int checks;
    bool succeeded;
};

std::string RandomToken(size_t length) {
    static const char alphabet[] = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
    std::string token;
    for (size_t i = 0; i < length; ++i) {
        token.push_back(alphabet[arc4random_uniform(sizeof(alphabet) - 1)]);
    }
    return token;
}

socklen_t AddressLength(const sockaddr_storage &address) {
    return address.ss_family == AF_INET6 ? (socklen_t)sizeof(sockaddr_in6) : (socklen_t)sizeof(sockaddr_in);
}

uint16_t AddressPort(const sockaddr_storage &address) {
    return address.ss_family == AF_INET6 ? ntohs(((const sockaddr_in6 *)&address)->sin6_port) :
        ntohs(((const sockaddr_in *)&address)->sin_port);
}

bool SameAddress(const sockaddr_storage &a, const sockaddr_storage &b) {
    if (a.ss_family != b.ss_family || AddressPort(a) != AddressPort(b)) return false;
    if (a.ss_family == AF_INET6) {
        return memcmp(&((const sockaddr_in6 *)&a)->sin6_addr, &((const sockaddr_in6 *)&b)->sin6_addr, sizeof(in6_addr)) == 0;
    }
    return a.ss_family == AF_INET && ((const sockaddr_in *)&a)->sin_addr.s_addr == ((const sockaddr_in *)&b)->sin_addr.s_addr;
}

bool GlobalAddress(const in6_addr &address) {
    return (address.s6_addr[0] & 0xE0) == 0x20;
}

bool PublicAddress(uint32_t address) {
    const uint8_t a = (uint8_t)(address >> 24);
    const uint8_t b = (uint8_t)(address >> 16);
    if (a == 0 || a == 10 || a == 127 || a >= 224) return false;
    if (a == 100 && (b & 0xC0) == 64) return false;
    if (a == 169 && b == 254) return false;
    if (a == 172 && (b & 0xF0) == 16) return false;
    if (a == 192 && b == 168) return false;
    return true;
}

std::string AddressText(const sockaddr_storage &address) {
    char text[INET6_ADDRSTRLEN];
    const void *bytes = address.ss_family == AF_INET6 ? (const void *)&((const sockaddr_in6 *)&address)->sin6_addr :
        (const void *)&((const sockaddr_in *)&address)->sin_addr;
    if (!inet_ntop(address.ss_family, bytes, text, sizeof(text))) {
        return std::string();
    }
    return text;
}

bool ParseAddress(const std::string &text, uint16_t port, sockaddr_storage *address) {
    memset(address, 0, sizeof(*address));
    sockaddr_in *v4 = (sockaddr_in *)address;
    sockaddr_in6 *v6 = (sockaddr_in6 *)address;
    if (inet_pton(AF_INET, text.c_str(), &v4->sin_addr) == 1) {
        v4->sin_family = AF_INET;
        v4->sin_port = htons(port);
        return true;
    }
    memset(address, 0, sizeof(*address));
    if (inet_pton(AF_INET6, text.c_str(), &v6->sin6_addr) == 1) {
        v6->sin6_family = AF_INET6;
        v6->sin6_port = htons(port);
        return true;
    }
    return false;
}

void PrepareSocket(int fd) {
    const int flags = fcntl(fd, F_GETFL, 0);
    if (flags >= 0) {
        fcntl(fd, F_SETFL, flags | O_NONBLOCK);
    }
    fcntl(fd, F_SETFD, FD_CLOEXEC);
#ifdef SO_NOSIGPIPE
    const int one = 1;
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
#endif
}

std::string Trim(const std::string &value) {
    size_t begin = 0;
    size_t end = value.size();
    while (begin < end && (value[begin] == ' ' || value[begin] == '\t' || value[begin] == '\r')) ++begin;
    while (end > begin && (value[end - 1] == ' ' || value[end - 1] == '\t' || value[end - 1] == '\r')) --end;
    return value.substr(begin, end - begin);
}

std::vector<std::string> Fields(const std::string &value) {
    std::vector<std::string> fields;
    size_t position = 0;
    while (position < value.size()) {
        while (position < value.size() && value[position] == ' ') ++position;
        size_t end = position;
        while (end < value.size() && value[end] != ' ') ++end;
        if (end > position) fields.push_back(value.substr(position, end - position));
        position = end;
    }
    return fields;
}

}

struct TGIOS6DataChannel {
    int udp4;
    int udp6;
    bool ipv4Route;
    int pair[2];
    int (*cancelled)(void *);
    void *context;
    std::string localUfrag;
    std::string localPassword;
    std::string offer;
    Ios6DtlsCertificate certificate;
    uint64_t tieBreaker;
    std::string remoteUfrag;
    std::string remotePassword;
    std::string remoteFingerprint;
    std::string remoteSetup;
    std::vector<Remote> remotes;
    int selected;
    Ios6DtlsTransport *dtls;
    Ios6GroupSctp *sctp;
    bool dtlsStarted;
    bool sctpStarted;
    bool wasOpen;
    int64_t lastKeepalive;
    std::vector<uint8_t> inbound;
    size_t inboundOffset;
    pthread_t thread;
    bool running;
    pthread_mutex_t mutex;
    pthread_cond_t condition;
    int state;
    bool stopping;

    TGIOS6DataChannel() :
    udp4(-1),
    udp6(-1),
    ipv4Route(false),
    cancelled(NULL),
    context(NULL),
    tieBreaker(0),
    selected(-1),
    dtls(NULL),
    sctp(NULL),
    dtlsStarted(false),
    sctpStarted(false),
    wasOpen(false),
    lastKeepalive(0),
    inboundOffset(0),
    running(false),
    state(ChannelConnecting),
    stopping(false) {
        pair[0] = -1;
        pair[1] = -1;
        pthread_mutex_init(&mutex, NULL);
        pthread_cond_init(&condition, NULL);
    }

    ~TGIOS6DataChannel() {
        delete sctp;
        delete dtls;
        if (udp4 >= 0) close(udp4);
        if (udp6 >= 0) close(udp6);
        if (pair[0] >= 0) close(pair[0]);
        if (pair[1] >= 0) close(pair[1]);
        pthread_cond_destroy(&condition);
        pthread_mutex_destroy(&mutex);
    }

    bool isCancelled() const {
        return cancelled && cancelled(context);
    }

    bool shouldStop() {
        pthread_mutex_lock(&mutex);
        const bool result = stopping;
        pthread_mutex_unlock(&mutex);
        return result;
    }

    void finish(int result) {
        pthread_mutex_lock(&mutex);
        if (state == ChannelConnecting || result == ChannelFailed) state = result;
        pthread_cond_broadcast(&condition);
        pthread_mutex_unlock(&mutex);
    }

    void sendDatagram(const sockaddr_storage &address, const uint8_t *data, size_t size) {
        const int fd = address.ss_family == AF_INET6 ? udp6 : udp4;
        if (fd >= 0) sendto(fd, data, size, 0, (const sockaddr *)&address, AddressLength(address));
    }

    bool sendToSelected(const uint8_t *data, size_t size) {
        if (selected < 0) return false;
        sendDatagram(remotes[selected].address, data, size);
        return true;
    }

    void sendCheck(Remote &remote, bool nominate) {
        const std::vector<uint8_t> request = tgcalls::group::BuildStunBindingRequest(
            remote.transaction, remoteUfrag + ":" + localUfrag, remotePassword, kPeerReflexivePriority, true, tieBreaker, nominate);
        sendDatagram(remote.address, &request[0], request.size());
    }

    int remoteIndex(const sockaddr_storage &address) const {
        for (size_t i = 0; i < remotes.size(); ++i) {
            if (SameAddress(remotes[i].address, address)) return (int)i;
        }
        return -1;
    }

    int addRemote(const sockaddr_storage &address, int64_t now) {
        const int existing = remoteIndex(address);
        if (existing >= 0) return existing;
        if (remotes.size() >= 32) return -1;
        Remote remote;
        memset(&remote, 0, sizeof(remote));
        remote.address = address;
        remote.transaction = StunTransactionId::random();
        remote.nextCheck = now;
        remotes.push_back(remote);
        return (int)remotes.size() - 1;
    }

    void select(int index) {
        if (selected >= 0 || index < 0) return;
        selected = index;
        lastKeepalive = tgcalls::rtp::MonotonicMicros();
        if (!dtlsStarted) {
            dtlsStarted = true;
            dtls->start();
        }
    }

    void handleStun(const uint8_t *data, size_t size, const sockaddr_storage &source, int64_t now) {
        StunMessage message;
        if (!tgcalls::group::ParseStunMessage(data, size, &message)) return;
        if (message.type == tgcalls::group::kStunBindingRequest) {
            const std::string prefix = localUfrag + ":";
            if (!message.hasUsername || message.username.compare(0, prefix.size(), prefix) != 0) return;
            if (!tgcalls::group::VerifyStunMessageIntegrity(data, size, message, localPassword)) return;
            const std::vector<uint8_t> response = source.ss_family == AF_INET6 ?
                tgcalls::group::BuildStunBindingSuccessIPv6(message.transactionId,
                    ((const sockaddr_in6 *)&source)->sin6_addr.s6_addr, AddressPort(source), localPassword) :
                tgcalls::group::BuildStunBindingSuccess(message.transactionId,
                    ntohl(((const sockaddr_in *)&source)->sin_addr.s_addr), AddressPort(source), localPassword);
            sendDatagram(source, &response[0], response.size());
            const int index = addRemote(source, now);
            if (index >= 0 && selected < 0 && !remotes[index].succeeded) remotes[index].nextCheck = now;
            return;
        }
        if (message.type != tgcalls::group::kStunBindingSuccess) return;
        for (size_t i = 0; i < remotes.size(); ++i) {
            if (remotes[i].transaction != message.transactionId) continue;
            if (!tgcalls::group::VerifyStunMessageIntegrity(data, size, message, remotePassword)) return;
            remotes[i].succeeded = true;
            select((int)i);
            return;
        }
    }

    void startSctpIfReady(int64_t now) {
        if (sctpStarted || !dtls->isReady()) return;
        sctpStarted = true;
        sctp->start(now, 0);
    }

    void receiveDatagrams(int fd, int64_t now) {
        uint8_t buffer[kDatagramLimit];
        for (;;) {
            sockaddr_storage source;
            socklen_t length = sizeof(source);
            const ssize_t received = recvfrom(fd, buffer, sizeof(buffer), 0, (sockaddr *)&source, &length);
            if (received < 0 && errno == EINTR) continue;
            if (received <= 0) return;
            if (source.ss_family != AF_INET && source.ss_family != AF_INET6) continue;
            const size_t size = (size_t)received;
            if (tgcalls::group::LooksLikeStun(buffer, size)) {
                handleStun(buffer, size, source, now);
            } else if (buffer[0] >= 20 && buffer[0] <= 63) {
                const int index = remoteIndex(source);
                if (index < 0) continue;
                if (selected < 0) select(index);
                if (index != selected) continue;
                dtls->receiveDatagram(buffer, size);
                startSctpIfReady(now);
            }
        }
    }

    void runChecks(int64_t now) {
        if (selected >= 0) {
            if (now - lastKeepalive >= kKeepaliveMicros) {
                lastKeepalive = now;
                Remote &remote = remotes[selected];
                remote.transaction = StunTransactionId::random();
                sendCheck(remote, false);
            }
            return;
        }
        for (size_t i = 0; i < remotes.size(); ++i) {
            Remote &remote = remotes[i];
            if (remote.nextCheck > now) continue;
            sendCheck(remote, true);
            ++remote.checks;
            remote.nextCheck = now + (remote.checks < kFastChecks ? kCheckIntervalMicros : kSlowCheckIntervalMicros);
        }
    }

    bool flushInbound() {
        while (inboundOffset < inbound.size()) {
            const ssize_t sent = send(pair[1], &inbound[inboundOffset], inbound.size() - inboundOffset, kSendFlags);
            if (sent < 0 && errno == EINTR) continue;
            if (sent < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) break;
            if (sent <= 0) return false;
            inboundOffset += (size_t)sent;
        }
        if (inboundOffset == inbound.size()) {
            inbound.clear();
            inboundOffset = 0;
        } else if (inboundOffset > kInboundLimit / 2) {
            inbound.erase(inbound.begin(), inbound.begin() + inboundOffset);
            inboundOffset = 0;
        }
        return true;
    }

    bool readOutbound(int64_t now) {
        uint8_t buffer[kMessageLimit];
        while (sctp->canSend() && sctp->queuedChunks() < kQueuedChunkLimit) {
            const ssize_t received = recv(pair[1], buffer, sizeof(buffer), 0);
            if (received < 0 && errno == EINTR) continue;
            if (received < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) return true;
            if (received <= 0) return false;
            if (!sctp->sendBinary(buffer, (size_t)received, now)) return false;
        }
        return true;
    }

    void run() {
        while (!shouldStop()) {
            int64_t now = tgcalls::rtp::MonotonicMicros();
            runChecks(now);
            if (dtlsStarted) {
                dtls->handleTimeout();
                startSctpIfReady(now);
            }
            if (sctpStarted) sctp->tick(now);
            if (dtls->isFailed() || dtls->isClosed() || (wasOpen && !sctp->isOpen())) break;
            if (!flushInbound()) break;
            pollfd items[3];
            items[0].fd = pair[1];
            items[0].events = 0;
            items[0].revents = 0;
            if (wasOpen && sctp->canSend() && sctp->queuedChunks() < kQueuedChunkLimit && inbound.size() < kInboundLimit) {
                items[0].events |= POLLIN;
            }
            if (inboundOffset < inbound.size()) items[0].events |= POLLOUT;
            nfds_t count = 1;
            if (udp4 >= 0) {
                items[count].fd = udp4;
                items[count].events = POLLIN;
                items[count].revents = 0;
                ++count;
            }
            if (udp6 >= 0) {
                items[count].fd = udp6;
                items[count].events = POLLIN;
                items[count].revents = 0;
                ++count;
            }
            const int ready = poll(items, count, kTickMilliseconds);
            if (ready < 0 && errno != EINTR) break;
            if (ready <= 0) continue;
            now = tgcalls::rtp::MonotonicMicros();
            bool failed = false;
            for (nfds_t i = 1; i < count; ++i) {
                if (items[i].revents & POLLNVAL) failed = true;
                if (items[i].revents & (POLLIN | POLLERR)) receiveDatagrams(items[i].fd, now);
            }
            if (failed) break;
            if (items[0].revents & (POLLERR | POLLNVAL)) break;
            if ((items[0].revents & (POLLIN | POLLHUP)) && !readOutbound(now)) break;
        }
        finish(ChannelFailed);
        shutdown(pair[1], SHUT_RDWR);
    }

    static void *threadMain(void *argument) {
        ((TGIOS6DataChannel *)argument)->run();
        return NULL;
    }

    bool gather(const sockaddr_storage *servers, size_t count, int milliseconds, sockaddr_storage *mapped4, bool *found4,
                sockaddr_storage *mapped6, bool *found6) {
        std::vector<StunTransactionId> transactions;
        for (size_t i = 0; i < count; ++i) transactions.push_back(StunTransactionId::random());
        const int64_t start = tgcalls::rtp::MonotonicMicros();
        const int64_t deadline = start + (int64_t)milliseconds * 1000;
        int64_t settle = 0;
        int64_t nextSend = start;
        std::vector<bool> answered(count, false);
        size_t answers = 0;
        *found4 = false;
        *found6 = false;
        while (!isCancelled()) {
            int64_t now = tgcalls::rtp::MonotonicMicros();
            const bool found = *found4 || *found6;
            if (now >= deadline || (found && (now >= settle || answers == count))) break;
            if (now >= nextSend) {
                for (size_t i = 0; i < count; ++i) {
                    if (answered[i]) continue;
                    const std::vector<uint8_t> request = tgcalls::group::BuildStunServerBindingRequest(transactions[i]);
                    sendDatagram(servers[i], &request[0], request.size());
                }
                nextSend = now + kGatherRetryMicros;
            }
            pollfd items[2];
            nfds_t sockets = 0;
            if (udp4 >= 0) {
                items[sockets].fd = udp4;
                items[sockets].events = POLLIN;
                items[sockets].revents = 0;
                ++sockets;
            }
            if (udp6 >= 0) {
                items[sockets].fd = udp6;
                items[sockets].events = POLLIN;
                items[sockets].revents = 0;
                ++sockets;
            }
            const int ready = poll(items, sockets, kTickMilliseconds * 2);
            if (ready < 0 && errno != EINTR) return found;
            if (ready <= 0) continue;
            uint8_t buffer[kDatagramLimit];
            for (nfds_t k = 0; k < sockets; ++k) {
                if (!(items[k].revents & (POLLIN | POLLERR))) continue;
                for (;;) {
                    sockaddr_storage source;
                    socklen_t length = sizeof(source);
                    const ssize_t received = recvfrom(items[k].fd, buffer, sizeof(buffer), 0, (sockaddr *)&source, &length);
                    if (received < 0 && errno == EINTR) continue;
                    if (received <= 0) break;
                    StunMessage message;
                    if (!tgcalls::group::ParseStunMessage(buffer, (size_t)received, &message) ||
                        message.type != tgcalls::group::kStunBindingSuccess || !message.hasMappedAddress) {
                        continue;
                    }
                    for (size_t i = 0; i < count; ++i) {
                        if (answered[i] || transactions[i] != message.transactionId) continue;
                        answered[i] = true;
                        ++answers;
                        const bool wasFound = *found4 || *found6;
                        if (message.mappedFamily == 4 && !*found4) {
                            *found4 = true;
                            memset(mapped4, 0, sizeof(*mapped4));
                            sockaddr_in *v4 = (sockaddr_in *)mapped4;
                            v4->sin_family = AF_INET;
                            memcpy(&v4->sin_addr.s_addr, message.mappedAddress, 4);
                            v4->sin_port = htons(message.mappedPort);
                        } else if (message.mappedFamily == 6 && !*found6) {
                            *found6 = true;
                            memset(mapped6, 0, sizeof(*mapped6));
                            sockaddr_in6 *v6 = (sockaddr_in6 *)mapped6;
                            v6->sin6_family = AF_INET6;
                            memcpy(&v6->sin6_addr, message.mappedAddress, 16);
                            v6->sin6_port = htons(message.mappedPort);
                        }
                        if (!wasFound && (*found4 || *found6)) settle = tgcalls::rtp::MonotonicMicros() + kGatherSettleMicros;
                    }
                }
            }
        }
        return *found4 || *found6;
    }

    bool localAddress(const sockaddr_storage &probe, sockaddr_storage *local) {
        const int fd = socket(probe.ss_family, SOCK_DGRAM, 0);
        if (fd < 0) return false;
        socklen_t length = sizeof(*local);
        const bool result = connect(fd, (const sockaddr *)&probe, AddressLength(probe)) == 0 &&
            getsockname(fd, (sockaddr *)local, &length) == 0 && local->ss_family == probe.ss_family;
        close(fd);
        return result;
    }

    int openSocket(int family, uint16_t *port) {
        const int fd = socket(family, SOCK_DGRAM, 0);
        if (fd < 0) return -1;
        PrepareSocket(fd);
        sockaddr_storage bound;
        memset(&bound, 0, sizeof(bound));
        bound.ss_family = (sa_family_t)family;
        if (family == AF_INET6) {
            const int only = 1;
            setsockopt(fd, IPPROTO_IPV6, IPV6_V6ONLY, &only, sizeof(only));
        }
        socklen_t length = sizeof(bound);
        if (bind(fd, (const sockaddr *)&bound, AddressLength(bound)) != 0 || getsockname(fd, (sockaddr *)&bound, &length) != 0) {
            close(fd);
            return -1;
        }
        *port = AddressPort(bound);
        return fd;
    }

    static void appendCandidate(std::string &candidates, int index, uint32_t priority, const sockaddr_storage &address,
                                uint16_t port, bool reflexive) {
        char line[240];
        snprintf(line, sizeof(line), "a=candidate:%d 1 udp %u %s %u typ %s\r\n", index, priority, AddressText(address).c_str(),
                 (unsigned)port, reflexive ? "srflx raddr 0.0.0.0 rport 0" : "host");
        candidates += line;
    }

    bool prepare(const sockaddr_storage *servers, size_t count, int milliseconds) {
        uint16_t port4 = 0, port6 = 0;
        udp4 = openSocket(AF_INET, &port4);
        udp6 = openSocket(AF_INET6, &port6);
        if (udp4 < 0 && udp6 < 0) return false;
        if (!certificate.generate()) return false;
        localUfrag = RandomToken(16);
        localPassword = RandomToken(32);
        tieBreaker = ((uint64_t)arc4random() << 32) | arc4random();
        sockaddr_storage probe4, probe6, local4, local6, mapped4, mapped6;
        memset(&probe4, 0, sizeof(probe4));
        memset(&probe6, 0, sizeof(probe6));
        memset(&local4, 0, sizeof(local4));
        memset(&local6, 0, sizeof(local6));
        memset(&mapped4, 0, sizeof(mapped4));
        memset(&mapped6, 0, sizeof(mapped6));
        bool hasProbe4 = false, hasProbe6 = false;
        for (size_t i = 0; i < count; ++i) {
            if (servers[i].ss_family == AF_INET && !hasProbe4) {
                probe4 = servers[i];
                hasProbe4 = true;
            } else if (servers[i].ss_family == AF_INET6 && !hasProbe6) {
                probe6 = servers[i];
                hasProbe6 = true;
            }
        }
        if (!hasProbe6) ParseAddress("2001:4860:4860::8888", 3478, &probe6);
        std::string candidates;
        bool host6 = false;
        if (udp4 >= 0 && hasProbe4 && localAddress(probe4, &local4)) {
            ipv4Route = true;
            if (PublicAddress(ntohl(((const sockaddr_in *)&local4)->sin_addr.s_addr))) {
                appendCandidate(candidates, 1, kHostPriority, local4, port4, false);
            }
        }
        if (udp6 >= 0 && localAddress(probe6, &local6) && GlobalAddress(((const sockaddr_in6 *)&local6)->sin6_addr)) {
            host6 = true;
            appendCandidate(candidates, 2, kHostPriority - 1, local6, port6, false);
        }
        bool found4 = false, found6 = false;
        if (count > 0 && gather(servers, count, milliseconds, &mapped4, &found4, &mapped6, &found6)) {
            if (found4) appendCandidate(candidates, 3, kServerReflexivePriority, mapped4, AddressPort(mapped4), true);
            if (found6 && !(host6 && memcmp(&((const sockaddr_in6 *)&mapped6)->sin6_addr, &((const sockaddr_in6 *)&local6)->sin6_addr,
                                             sizeof(in6_addr)) == 0 && AddressPort(mapped6) == port6)) {
                appendCandidate(candidates, 4, kServerReflexivePriority - 1, mapped6, AddressPort(mapped6), true);
            }
        }
        if (candidates.empty() || isCancelled()) return false;
        char origin[96];
        snprintf(origin, sizeof(origin), "o=- %u%u 2 IN IP4 127.0.0.1\r\n", arc4random() % 1000000000U, arc4random() % 1000000000U);
        offer = std::string("v=0\r\n") + origin +
            "s=-\r\n"
            "t=0 0\r\n"
            "a=group:BUNDLE 0\r\n"
            "a=msid-semantic: WMS\r\n"
            "m=application 9 UDP/DTLS/SCTP webrtc-datachannel\r\n"
            "c=IN IP4 0.0.0.0\r\n"
            "a=setup:actpass\r\n"
            "a=mid:0\r\n"
            "a=sendrecv\r\n"
            "a=sctp-port:5000\r\n"
            "a=max-message-size:262144\r\n"
            "a=ice-ufrag:" + localUfrag + "\r\n"
            "a=ice-pwd:" + localPassword + "\r\n"
            "a=fingerprint:sha-256 " + certificate.fingerprint() + "\r\n" +
            candidates +
            "a=end-of-candidates\r\n";
        return true;
    }

    void addCandidate(const std::string &host, uint16_t port, int64_t now) {
        sockaddr_storage address;
        if (!ParseAddress(host, port, &address)) return;
        if (address.ss_family == AF_INET6) {
            if (udp6 >= 0) addRemote(address, now);
            return;
        }
        if (udp4 >= 0 && ipv4Route) {
            addRemote(address, now);
            return;
        }
        if (udp6 < 0) return;
        char service[8];
        snprintf(service, sizeof(service), "%u", (unsigned)port);
        addrinfo hints;
        memset(&hints, 0, sizeof(hints));
        hints.ai_family = AF_UNSPEC;
        hints.ai_socktype = SOCK_DGRAM;
#ifdef AI_DEFAULT
        hints.ai_flags = AI_DEFAULT;
#endif
        addrinfo *results = NULL;
        if (getaddrinfo(host.c_str(), service, &hints, &results) != 0) return;
        for (addrinfo *item = results; item; item = item->ai_next) {
            if (item->ai_family != AF_INET6 || item->ai_addrlen > sizeof(sockaddr_storage)) continue;
            sockaddr_storage synthesized;
            memset(&synthesized, 0, sizeof(synthesized));
            memcpy(&synthesized, item->ai_addr, item->ai_addrlen);
            addRemote(synthesized, now);
        }
        freeaddrinfo(results);
    }

    bool parseAnswer(const char *answer) {
        const std::string text(answer);
        const int64_t now = tgcalls::rtp::MonotonicMicros();
        size_t position = 0;
        while (position < text.size()) {
            size_t end = text.find('\n', position);
            if (end == std::string::npos) end = text.size();
            const std::string line = Trim(text.substr(position, end - position));
            position = end + 1;
            if (line.compare(0, 12, "a=ice-ufrag:") == 0) {
                remoteUfrag = Trim(line.substr(12));
            } else if (line.compare(0, 10, "a=ice-pwd:") == 0) {
                remotePassword = Trim(line.substr(10));
            } else if (line.compare(0, 14, "a=fingerprint:") == 0) {
                const std::vector<std::string> fields = Fields(line.substr(14));
                if (fields.size() == 2 && strcasecmp(fields[0].c_str(), "sha-256") == 0) remoteFingerprint = fields[1];
            } else if (line.compare(0, 8, "a=setup:") == 0) {
                remoteSetup = Trim(line.substr(8));
            } else if (line.compare(0, 12, "a=candidate:") == 0) {
                const std::vector<std::string> fields = Fields(line.substr(12));
                if (fields.size() < 8 || fields[1] != "1" || strcasecmp(fields[2].c_str(), "udp") != 0 || fields[6] != "typ") continue;
                const long port = strtol(fields[5].c_str(), NULL, 10);
                if (port <= 0 || port > 65535) continue;
                addCandidate(fields[4], (uint16_t)port, now);
            }
        }
        return !remoteUfrag.empty() && !remotePassword.empty() && !remoteFingerprint.empty();
    }

    int connectWith(const char *answer, int milliseconds) {
        if (!answer || dtls || !parseAnswer(answer)) return -1;
        dtls = new Ios6DtlsTransport([this](const uint8_t *data, size_t size) {
            return sendToSelected(data, size);
        });
        dtls->setRequiresSrtp(false);
        dtls->setExtendedMasterSecret(true);
        if (!dtls->configure(certificate.certificate(), certificate.privateKey(), "sha-256", remoteFingerprint,
                             remoteSetup, true)) {
            return -1;
        }
        sctp = new Ios6GroupSctp([this](const uint8_t *data, size_t size) {
            dtls->sendApplicationData(data, size);
        }, [this](const std::string &message) {
            if (inbound.size() < kInboundLimit) inbound.insert(inbound.end(), message.begin(), message.end());
        }, [this](bool open) {
            if (open) {
                wasOpen = true;
                finish(ChannelOpen);
            }
        });
        sctp->configureChannel(dtls->isClient() ? 0 : 1, RandomToken(16));
        dtls->setApplicationDataCallback([this](const uint8_t *data, size_t size) {
            sctp->receivePacket(data, size, tgcalls::rtp::MonotonicMicros());
        });
        if (socketpair(AF_UNIX, SOCK_STREAM, 0, pair) != 0) {
            pair[0] = pair[1] = -1;
            return -1;
        }
        PrepareSocket(pair[1]);
#ifdef SO_NOSIGPIPE
        const int one = 1;
        setsockopt(pair[0], SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
#endif
        fcntl(pair[0], F_SETFD, FD_CLOEXEC);
        if (pthread_create(&thread, NULL, threadMain, this) != 0) return -1;
        running = true;
        pthread_mutex_lock(&mutex);
        struct timeval started;
        gettimeofday(&started, NULL);
        const int64_t deadline = (int64_t)started.tv_sec * 1000 + started.tv_usec / 1000 + milliseconds;
        while (state == ChannelConnecting) {
            struct timeval current;
            gettimeofday(&current, NULL);
            const int64_t nowMilliseconds = (int64_t)current.tv_sec * 1000 + current.tv_usec / 1000;
            if (nowMilliseconds >= deadline) break;
            pthread_mutex_unlock(&mutex);
            const bool stop = isCancelled();
            pthread_mutex_lock(&mutex);
            if (stop) break;
            const int64_t wake = nowMilliseconds + 100 < deadline ? nowMilliseconds + 100 : deadline;
            timespec until;
            until.tv_sec = (time_t)(wake / 1000);
            until.tv_nsec = (long)(wake % 1000) * 1000000L;
            pthread_cond_timedwait(&condition, &mutex, &until);
        }
        const bool open = state == ChannelOpen;
        pthread_mutex_unlock(&mutex);
        return open ? pair[0] : -1;
    }

    void stop() {
        if (!running) return;
        pthread_mutex_lock(&mutex);
        stopping = true;
        pthread_mutex_unlock(&mutex);
        pthread_join(thread, NULL);
        running = false;
    }
};

extern "C" TGIOS6DataChannel *TGIOS6DataChannelCreate(const struct sockaddr_storage *stunServers, size_t stunServerCount,
                                                      int gatherMilliseconds, int (*cancelled)(void *), void *context) {
    TGIOS6DataChannel *channel = new TGIOS6DataChannel();
    channel->cancelled = cancelled;
    channel->context = context;
    if (!channel->prepare(stunServers, stunServerCount, gatherMilliseconds)) {
        delete channel;
        return NULL;
    }
    return channel;
}

extern "C" const char *TGIOS6DataChannelOffer(const TGIOS6DataChannel *channel) {
    return channel ? channel->offer.c_str() : NULL;
}

extern "C" int TGIOS6DataChannelConnect(TGIOS6DataChannel *channel, const char *answer, int timeoutMilliseconds) {
    return channel ? channel->connectWith(answer, timeoutMilliseconds) : -1;
}

extern "C" void TGIOS6DataChannelDestroy(TGIOS6DataChannel *channel) {
    if (!channel) return;
    channel->stop();
    delete channel;
}
