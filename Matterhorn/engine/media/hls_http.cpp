#include "media/hls_http.h"
#include "media/hls.h"
#include "platform/clock.h"
#include "platform/entropy.h"

#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <pthread.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

namespace mh::media {
namespace {

constexpr usize workerCount = 4;
constexpr usize workerStack = 128 * 1024;
constexpr int waitingPollMs = 40;
constexpr u64 paddingIntervalUs = 1000000;
constexpr usize maxServers = 16;
pthread_mutex_t serverCountMutex = PTHREAD_MUTEX_INITIALIZER;
usize serverCount = 0;

class Server {
public:
    ~Server() { stop(); }
    bool start(usize threads = workerCount);
    void stop();
    void show(Ref<HlsStream>);
    void showPlaylist(Vector<u8, Pool::Image>&&);
    bool address(HlsAddress&);
    bool isBroken() const { return __atomic_load_n(&broken, __ATOMIC_ACQUIRE); }

private:
    static void workerEntry(void*);
    void worker();
    void serve(int);
    void sendPlaylist(int, const Vector<u8, Pool::Image>&, bool head);
    void sendSegment(int, HlsStream&, u64 generation, u64 index, bool head, bool chunked);
    void markBroken() { __atomic_store_n(&broken, true, __ATOMIC_RELEASE); }
    bool isCurrent(u64 generation);
    Ref<HlsStream> stream(u64 generation);
    platform::Mutex mutex;
    Ref<HlsStream> current;
    Vector<u8, Pool::Image> playlist;
    u64 currentGeneration { 0 };
    platform::Thread workers[workerCount];
    int active[workerCount] { -1, -1, -1, -1 };
    int listener { -1 };
    u16 port { 0 };
    bool stopping { false };
    bool counted { false };
    bool broken { false };
    char prefix[40] {};
};

bool timeoutUntil(int fd, int option, u64 deadline)
{
    const u64 now = platform::monotonicMicroseconds();
    if (now >= deadline)
        return false;
    const u64 remaining = deadline - now;
    timeval timeout { static_cast<time_t>(remaining / 1000000), static_cast<suseconds_t>(remaining % 1000000) };
    return setsockopt(fd, SOL_SOCKET, option, &timeout, sizeof(timeout)) == 0;
}

bool sendAll(int fd, const void* input, usize size)
{
    auto* bytes = static_cast<const u8*>(input);
    const u64 deadline = platform::monotonicMicroseconds() + 15000000;
    while (size) {
        if (!timeoutUntil(fd, SO_SNDTIMEO, deadline))
            return false;
#if defined(MSG_NOSIGNAL)
        ssize_t written = send(fd, bytes, size, MSG_NOSIGNAL);
#else
        ssize_t written = send(fd, bytes, size, 0);
#endif
        if (written < 0 && errno == EINTR)
            continue;
        if (written <= 0)
            return false;
        bytes += written;
        size -= static_cast<usize>(written);
    }
    return true;
}

void simpleResponse(int fd, int status, const char* message, const char* extra = "")
{
    char header[512];
    int count = snprintf(header, sizeof(header), "HTTP/1.1 %d %s\r\nConnection: close\r\nContent-Length: 0\r\n%s\r\n", status, message, extra);
    if (count > 0 && static_cast<usize>(count) < sizeof(header))
        sendAll(fd, header, static_cast<usize>(count));
}

bool number(const char*& cursor, u64& value)
{
    if (*cursor < '0' || *cursor > '9')
        return false;
    value = 0;
    do {
        unsigned digit = static_cast<unsigned>(*cursor++ - '0');
        if (value > (static_cast<u64>(-1) - digit) / 10)
            return false;
        value = value * 10 + digit;
    } while (*cursor >= '0' && *cursor <= '9');
    return true;
}

bool sendChunk(int fd, const Vector<u8, Pool::Image>& bytes, bool chunked)
{
    if (!chunked)
        return sendAll(fd, bytes.data(), bytes.size());
    char size[24];
    const int length = snprintf(size, sizeof(size), "%zx\r\n", bytes.size());
    return sendAll(fd, size, static_cast<usize>(length)) && sendAll(fd, bytes.data(), bytes.size()) && sendAll(fd, "\r\n", 2);
}

bool peerClosed(int fd)
{
    pollfd wait { fd, POLLIN, 0 };
    if (poll(&wait, 1, waitingPollMs) <= 0)
        return false;
    char byte;
    return (wait.revents & (POLLERR | POLLHUP | POLLNVAL)) || recv(fd, &byte, 1, 0) <= 0;
}

bool Server::start(usize threads)
{
    pthread_mutex_lock(&serverCountMutex);
    if (serverCount < maxServers) {
        ++serverCount;
        counted = true;
    }
    pthread_mutex_unlock(&serverCountMutex);
    if (!counted)
        return false;
    u8 random[16];
    if (!platform::fillRandom(random, sizeof(random)))
        return false;
    static constexpr char digits[] = "0123456789abcdef";
    char* cursor = prefix;
    *cursor++ = '/';
    for (const u8 byte : random) {
        *cursor++ = digits[byte >> 4];
        *cursor++ = digits[byte & 15];
    }
    *cursor = '/';
    listener = socket(AF_INET, SOCK_STREAM, 0);
    if (listener < 0)
        return false;
    int flags = fcntl(listener, F_GETFL, 0);
    if (flags < 0 || fcntl(listener, F_SETFL, flags | O_NONBLOCK) < 0
        || fcntl(listener, F_SETFD, FD_CLOEXEC) < 0)
        return false;
    sockaddr_in address {};
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    address.sin_port = 0;
    if (bind(listener, reinterpret_cast<sockaddr*>(&address), sizeof(address)) < 0 || listen(listener, 8) < 0)
        return false;
    socklen_t length = sizeof(address);
    if (getsockname(listener, reinterpret_cast<sockaddr*>(&address), &length) < 0)
        return false;
    port = ntohs(address.sin_port);
    for (usize index = 0; index < threads; ++index) {
        if (!workers[index].start(workerEntry, this, workerStack, "matterhorn.media"))
            return false;
    }
    return true;
}

void Server::stop()
{
    {
        platform::MutexLocker lock(mutex);
        if (stopping)
            return;
        stopping = true;
        if (listener >= 0)
            shutdown(listener, SHUT_RDWR);
        for (int fd : active) {
            if (fd >= 0)
                shutdown(fd, SHUT_RDWR);
        }
    }
    for (auto& thread : workers)
        thread.join();
    current.reset();
    if (listener >= 0) {
        close(listener);
        listener = -1;
    }
    if (counted) {
        pthread_mutex_lock(&serverCountMutex);
        --serverCount;
        pthread_mutex_unlock(&serverCountMutex);
        counted = false;
    }
}

void Server::show(Ref<HlsStream> stream)
{
    platform::MutexLocker lock(mutex);
    current = move(stream);
    ++currentGeneration;
}

void Server::showPlaylist(Vector<u8, Pool::Image>&& text)
{
    platform::MutexLocker lock(mutex);
    playlist = move(text);
    ++currentGeneration;
}

bool Server::address(HlsAddress& address)
{
    platform::MutexLocker lock(mutex);
    if (!current && playlist.isEmpty())
        return false;
    const int written = snprintf(address.url, sizeof(address.url), "http://127.0.0.1:%u%s%llu/index.m3u8", port, prefix,
        static_cast<unsigned long long>(currentGeneration));
    address.origin = current ? current->origin() : 0;
    return written > 0 && static_cast<usize>(written) < sizeof(address.url);
}

bool Server::isCurrent(u64 generation)
{
    platform::MutexLocker lock(mutex);
    return !stopping && current && generation == currentGeneration;
}

Ref<HlsStream> Server::stream(u64 generation)
{
    platform::MutexLocker lock(mutex);
    return generation == currentGeneration ? current : Ref<HlsStream>();
}

void Server::workerEntry(void* context)
{
    static_cast<Server*>(context)->worker();
}

void Server::worker()
{
    for (;;) {
        {
            platform::MutexLocker lock(mutex);
            if (stopping)
                return;
        }
        pollfd wait { listener, POLLIN, 0 };
        int ready = poll(&wait, 1, 1000);
        if (ready < 0) {
            if (errno == EINTR)
                continue;
            return markBroken();
        }
        if (!ready)
            continue;
        if (!(wait.revents & POLLIN)) {
            if (wait.revents & (POLLERR | POLLHUP | POLLNVAL))
                return markBroken();
            continue;
        }
        int fd = accept(listener, nullptr, nullptr);
        if (fd < 0) {
            if (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK)
                continue;
            return markBroken();
        }
        int clientFlags = fcntl(fd, F_GETFL, 0);
        if (clientFlags < 0 || fcntl(fd, F_SETFL, clientFlags & ~O_NONBLOCK) < 0
            || fcntl(fd, F_SETFD, FD_CLOEXEC) < 0) {
            close(fd);
            continue;
        }
        usize slot = workerCount;
        {
            platform::MutexLocker lock(mutex);
            if (!stopping) {
                for (usize index = 0; index < workerCount; ++index) {
                    if (active[index] < 0) {
                        active[index] = fd;
                        slot = index;
                        break;
                    }
                }
            }
        }
        if (slot == workerCount) {
            close(fd);
            continue;
        }
#if defined(SO_NOSIGPIPE)
        int enabled = 1;
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, sizeof(enabled));
#endif
        serve(fd);
        {
            platform::MutexLocker lock(mutex);
            active[slot] = -1;
        }
        close(fd);
    }
}

void Server::serve(int fd)
{
    char request[8193];
    usize size = 0;
    const u64 deadline = platform::monotonicMicroseconds() + 4000000;
    while (size < sizeof(request) - 1) {
        if (!timeoutUntil(fd, SO_RCVTIMEO, deadline))
            return;
        ssize_t count = recv(fd, request + size, sizeof(request) - 1 - size, 0);
        if (count < 0 && errno == EINTR)
            continue;
        if (count <= 0)
            return;
        size += static_cast<usize>(count);
        request[size] = 0;
        if (strstr(request, "\r\n\r\n"))
            break;
    }
    if (!strstr(request, "\r\n\r\n")) {
        simpleResponse(fd, 431, "Request Header Fields Too Large");
        return;
    }
    char* lineEnd = strstr(request, "\r\n");
    *lineEnd = 0;
    char* methodEnd = strchr(request, ' ');
    if (!methodEnd) {
        simpleResponse(fd, 400, "Bad Request");
        return;
    }
    *methodEnd = 0;
    bool head = !strcmp(request, "HEAD");
    if (!head && strcmp(request, "GET")) {
        simpleResponse(fd, 405, "Method Not Allowed", "Allow: GET, HEAD\r\n");
        return;
    }
    char* path = methodEnd + 1;
    char* version = strchr(path, ' ');
    if (!version || (strcmp(version + 1, "HTTP/1.1") && strcmp(version + 1, "HTTP/1.0"))) {
        simpleResponse(fd, 400, "Bad Request");
        return;
    }
    const bool chunked = !strcmp(version + 1, "HTTP/1.1");
    *version = 0;
    usize prefixLength = strlen(prefix);
    if (strncmp(path, prefix, prefixLength)) {
        simpleResponse(fd, 404, "Not Found");
        return;
    }
    const char* cursor = path + prefixLength;
    u64 generation = 0;
    if (!number(cursor, generation) || *cursor++ != '/') {
        simpleResponse(fd, 404, "Not Found");
        return;
    }
    bool isPlaylist = !strcmp(cursor, "index.m3u8");
    u64 sequence = 0;
    if (!isPlaylist && (!number(cursor, sequence) || strcmp(cursor, ".ts"))) {
        simpleResponse(fd, 404, "Not Found");
        return;
    }
    if (!playlist.isEmpty() && isPlaylist && generation == 1)
        return sendPlaylist(fd, playlist, head);
    const auto source = stream(generation);
    if (!source || (!isPlaylist && !source->contains(sequence))) {
        simpleResponse(fd, 404, "Not Found");
        return;
    }
    if (!isPlaylist)
        return sendSegment(fd, *source, generation, sequence, head, chunked);
    Vector<u8, Pool::Image> body;
    source->playlist(body);
    sendPlaylist(fd, body, head);
}

void Server::sendPlaylist(int fd, const Vector<u8, Pool::Image>& body, bool head)
{
    char header[256];
    const int length = snprintf(header, sizeof(header), "HTTP/1.1 200 OK\r\nContent-Type: application/vnd.apple.mpegurl\r\nContent-Length: %zu\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n", body.size());
    if (sendAll(fd, header, static_cast<usize>(length)) && !head)
        sendAll(fd, body.data(), body.size());
}

void Server::sendSegment(int fd, HlsStream& stream, u64 generation, u64 index, bool head, bool chunked)
{
    char header[256];
    const int length = snprintf(header, sizeof(header), "HTTP/1.1 200 OK\r\nContent-Type: video/mp2t\r\n%sCache-Control: no-store\r\nConnection: close\r\n\r\n",
        chunked ? "Transfer-Encoding: chunked\r\n" : "");
    if (!sendAll(fd, header, static_cast<usize>(length)) || head)
        return;
    HlsStream::Segment segment(index, stream.hasVideo(), stream.hasAudio());
    Vector<u8, Pool::Image> output;
    u64 lastSent = platform::monotonicMicroseconds();
    while (isCurrent(generation)) {
        output.resize(0);
        const auto result = stream.read(segment, output);
        if (result == HlsStream::Read::Failed)
            return;
        const u64 now = platform::monotonicMicroseconds();
        if (output.isEmpty() && result == HlsStream::Read::Waiting && now - lastSent >= paddingIntervalUs)
            HlsStream::appendPadding(output);
        if (!output.isEmpty()) {
            if (!sendChunk(fd, output, chunked))
                return;
            lastSent = now;
        }
        if (result == HlsStream::Read::Finished) {
            if (chunked)
                sendAll(fd, "0\r\n\r\n", 5);
            return;
        }
        if (result == HlsStream::Read::Waiting && peerClosed(fd))
            return;
    }
}

void destroyServer(void* opaque)
{
    auto* server = static_cast<Server*>(opaque);
    destroyAt(server);
    memory::deallocate(Pool::Image, server, sizeof(Server));
}

}

bool openHlsHttp(u32 id, const void* owner, i64 target, HlsAddress& address)
{
    auto session = findMseSession(id, owner);
    auto stream = HlsStream::create(session, target);
    if (!stream)
        return false;
    u64 epoch = 0;
    Server* broken = nullptr;
    {
        platform::MutexLocker lock(session->mutex);
        if (session->closed)
            return false;
        if (auto* server = static_cast<Server*>(session->hlsServer)) {
            if (!server->isBroken()) {
                server->show(move(stream));
                return server->address(address);
            }
            broken = server;
            session->hlsServer = nullptr;
        }
        epoch = session->hlsEpoch;
    }
    if (broken)
        destroyServer(broken);
    void* storage = memory::tryAllocate(Pool::Image, sizeof(Server));
    if (!storage)
        return false;
    auto* server = constructAt<Server>(storage);
    if (server->start()) {
        platform::MutexLocker lock(session->mutex);
        if (!session->closed && session->hlsEpoch == epoch && !session->hlsServer) {
            session->hlsServer = server;
            session->closeHlsServer = destroyServer;
            server->show(move(stream));
            return server->address(address);
        }
    }
    destroyServer(server);
    return false;
}

void* openHlsPlaylist(Vector<u8, Pool::Image>&& playlist, HlsAddress& address)
{
    void* storage = memory::tryAllocate(Pool::Image, sizeof(Server));
    if (!storage)
        return nullptr;
    auto* server = constructAt<Server>(storage);
    server->showPlaylist(move(playlist));
    if (server->start(1) && server->address(address))
        return server;
    destroyServer(server);
    return nullptr;
}

void closeHlsPlaylist(void* server)
{
    destroyServer(server);
}

void closeHlsStream(u32 id, const void* owner)
{
    auto session = findMseSession(id, owner);
    if (!session)
        return;
    platform::MutexLocker lock(session->mutex);
    if (auto* server = static_cast<Server*>(session->hlsServer))
        server->show({});
}

}
