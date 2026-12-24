#include "media/hls_http.h"
#include "media/hls.h"
#include "platform/clock.h"

#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <netinet/in.h>
#include <pthread.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

namespace mh::media {
namespace {

constexpr usize workerCount = 2;
constexpr usize maxGenerations = 128;
constexpr u64 generationLifetimeUs = 120000000;
constexpr usize maxServers = 4;
pthread_mutex_t serverCountMutex = PTHREAD_MUTEX_INITIALIZER;
usize serverCount = 0;

struct RetainedSegment {
    Ref<HlsSegmentData> data;
    u64 touched { 0 };
};

struct Generation {
    Ref<HlsSnapshot> snapshot;
    Vector<RetainedSegment, Pool::Image> segments;
    u64 touched { 0 };
};

class Server {
public:
    explicit Server(Ref<MseSession> session) : playlist(move(session)) {}
    ~Server() { stop(); }
    bool start();
    void stop();
    bool url(char*, usize);

private:
    static void* workerEntry(void*);
    void worker();
    void serve(int);
    Ref<HlsSnapshot> refresh();
    bool findSegment(u64, u64, Ref<HlsSnapshot>&, Ref<HlsSegmentData>&);
    void cleanup(u64);
    HlsPlaylist playlist;
    platform::Mutex mutex;
    platform::Mutex refreshMutex;
    Generation generations[maxGenerations];
    pthread_t workers[workerCount] {};
    int active[workerCount] { -1, -1 };
    usize workersStarted { 0 };
    int listener { -1 };
    u16 port { 0 };
    bool stopping { false };
    bool counted { false };
    char prefix[48] {};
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

void rangeError(int fd, usize size)
{
    char extra[128];
    snprintf(extra, sizeof(extra), "Content-Range: bytes */%zu\r\nAccept-Ranges: bytes\r\n", size);
    simpleResponse(fd, 416, "Range Not Satisfiable", extra);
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

bool Server::start()
{
    pthread_mutex_lock(&serverCountMutex);
    if (serverCount < maxServers) {
        ++serverCount;
        counted = true;
    }
    pthread_mutex_unlock(&serverCountMutex);
    if (!counted)
        return false;
    char path[128];
    if (!playlist.address(0, path, sizeof(path)))
        return false;
    const char* slash = strchr(path + 1, '/');
    if (!slash || static_cast<usize>(slash - path + 1) >= sizeof(prefix))
        return false;
    memcpy(prefix, path, slash - path + 1);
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
    for (; workersStarted < workerCount; ++workersStarted) {
        if (pthread_create(&workers[workersStarted], nullptr, workerEntry, this) != 0)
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
    for (usize index = 0; index < workersStarted; ++index)
        pthread_join(workers[index], nullptr);
    workersStarted = 0;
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

bool Server::url(char* output, usize capacity)
{
    if (!output || !capacity || !port)
        return false;
    int written = snprintf(output, capacity, "http://127.0.0.1:%u%s0/index.m3u8", port, prefix);
    if (written < 0 || static_cast<usize>(written) >= capacity) {
        output[0] = 0;
        return false;
    }
    return true;
}

void* Server::workerEntry(void* context)
{
    static_cast<Server*>(context)->worker();
    return nullptr;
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
            return;
        }
        if (!ready)
            continue;
        if (!(wait.revents & POLLIN)) {
            if (wait.revents & (POLLERR | POLLHUP | POLLNVAL))
                return;
            continue;
        }
        int fd = accept(listener, nullptr, nullptr);
        if (fd < 0) {
            if (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK)
                continue;
            return;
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

void Server::cleanup(u64 now)
{
    for (auto& entry : generations) {
        if (entry.snapshot && now - entry.touched >= generationLifetimeUs) {
            entry.snapshot.reset();
            entry.segments.clear();
        } else {
            for (usize index = 0; index < entry.segments.size();) {
                if (now - entry.segments[index].touched >= generationLifetimeUs)
                    entry.segments.remove(index);
                else
                    ++index;
            }
        }
    }
}

Ref<HlsSnapshot> Server::refresh()
{
    platform::MutexLocker refreshLock(refreshMutex);
    {
        platform::MutexLocker lock(mutex);
        cleanup(platform::monotonicMicroseconds());
    }
    auto current = playlist.snapshot();
    if (!current)
        return {};
    platform::MutexLocker lock(mutex);
    const u64 now = platform::monotonicMicroseconds();
    cleanup(now);
    Generation* selected = nullptr;
    for (auto& entry : generations) {
        if (entry.snapshot && entry.snapshot->identity() == current->identity()) {
            selected = &entry;
            break;
        }
        if (!entry.snapshot && !selected)
            selected = &entry;
    }
    if (!selected)
        return {};
    usize newSegments = 0;
    for (const auto& data : current->segments()) {
        bool found = false;
        for (const auto& retained : selected->segments)
            found = found || retained.data->sequence() == data->sequence();
        if (!found)
            ++newSegments;
    }
    if (newSegments > 256 - selected->segments.size())
        return {};
    for (const auto& data : current->segments()) {
        RetainedSegment* found = nullptr;
        for (auto& retained : selected->segments) {
            if (retained.data->sequence() == data->sequence()) {
                found = &retained;
                break;
            }
        }
        if (!found) {
            auto& added = selected->segments.emplace();
            added.data = data;
            found = &added;
        }
        found->touched = now;
    }
    selected->snapshot = current;
    selected->touched = now;
    return current;
}

bool Server::findSegment(u64 identity, u64 sequence, Ref<HlsSnapshot>& snapshot, Ref<HlsSegmentData>& segment)
{
    platform::MutexLocker lock(mutex);
    const u64 now = platform::monotonicMicroseconds();
    cleanup(now);
    for (auto& entry : generations) {
        if (entry.snapshot && entry.snapshot->identity() == identity) {
            for (auto& retained : entry.segments) {
                if (retained.data->sequence() == sequence) {
                    entry.touched = retained.touched = now;
                    snapshot = entry.snapshot;
                    segment = retained.data;
                    return true;
                }
            }
            return false;
        }
    }
    return false;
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
    *version = 0;
    usize prefixLength = strlen(prefix);
    if (strncmp(path, prefix, prefixLength)) {
        simpleResponse(fd, 404, "Not Found");
        return;
    }
    const char* cursor = path + prefixLength;
    u64 identity = 0;
    if (!number(cursor, identity) || *cursor++ != '/') {
        simpleResponse(fd, 404, "Not Found");
        return;
    }
    bool isPlaylist = !strcmp(cursor, "index.m3u8");
    u64 sequence = 0;
    if (!isPlaylist && (!number(cursor, sequence) || strcmp(cursor, ".ts"))) {
        simpleResponse(fd, 404, "Not Found");
        return;
    }
    Ref<HlsSnapshot> snapshot;
    Ref<HlsSegmentData> segment;
    if (isPlaylist) {
        snapshot = refresh();
        if (!snapshot) {
            simpleResponse(fd, 503, "Service Unavailable", "Retry-After: 1\r\n");
            return;
        }
        if (snapshot->identity() != identity) {
            char location[256];
            snprintf(location, sizeof(location), "Location: %s%llu/index.m3u8\r\nCache-Control: no-store\r\n", prefix,
                static_cast<unsigned long long>(snapshot->identity()));
            simpleResponse(fd, 302, "Found", location);
            return;
        }
    } else {
        if (!findSegment(identity, sequence, snapshot, segment)) {
            simpleResponse(fd, 404, "Not Found");
            return;
        }
    }
    const Vector<u8, Pool::Image>* body = isPlaylist ? &snapshot->playlist() : &segment->data();
    usize begin = 0;
    usize end = body->size();
    bool partial = false;
    char* header = lineEnd + 2;
    while (*header && strncmp(header, "\r\n", 2)) {
        char* next = strstr(header, "\r\n");
        if (!next) {
            simpleResponse(fd, 400, "Bad Request");
            return;
        }
        *next = 0;
        if (!head && !strncasecmp(header, "Range:", 6)) {
            const char* range = header + 6;
            while (*range == ' ' || *range == '\t')
                ++range;
            if (partial || strncmp(range, "bytes=", 6)) {
                rangeError(fd, body->size());
                return;
            }
            range += 6;
            if (strchr(range, ',')) {
                header = next + 2;
                continue;
            }
            u64 first = 0, last = 0;
            if (*range == '-') {
                ++range;
                if (!number(range, last) || *range || !last || !end) {
                    rangeError(fd, body->size());
                    return;
                }
                begin = last >= end ? 0 : end - static_cast<usize>(last);
            } else {
                if (!number(range, first) || *range++ != '-' || first >= end) {
                    rangeError(fd, body->size());
                    return;
                }
                begin = static_cast<usize>(first);
                if (*range) {
                    if (!number(range, last) || *range || last < first) {
                        rangeError(fd, body->size());
                        return;
                    }
                    if (last < end - 1)
                        end = static_cast<usize>(last) + 1;
                }
            }
            partial = true;
        }
        header = next + 2;
    }
    char response[512];
    int count;
    if (partial) {
        count = snprintf(response, sizeof(response), "HTTP/1.1 206 Partial Content\r\nContent-Type: %s\r\nContent-Length: %zu\r\nContent-Range: bytes %zu-%zu/%zu\r\nAccept-Ranges: bytes\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n",
            isPlaylist ? "application/vnd.apple.mpegurl" : "video/mp2t", end - begin, begin, end - 1, body->size());
    } else {
        count = snprintf(response, sizeof(response), "HTTP/1.1 200 OK\r\nContent-Type: %s\r\nContent-Length: %zu\r\nAccept-Ranges: bytes\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n",
            isPlaylist ? "application/vnd.apple.mpegurl" : "video/mp2t", end - begin);
    }
    if (count > 0 && static_cast<usize>(count) < sizeof(response) && sendAll(fd, response, static_cast<usize>(count)) && !head)
        sendAll(fd, body->data() + begin, end - begin);
}

void destroyServer(void* opaque)
{
    auto* server = static_cast<Server*>(opaque);
    destroyAt(server);
    memory::deallocate(Pool::Image, server, sizeof(Server));
}

}

bool openHlsHttp(u32 id, const void* owner, char* url, usize capacity)
{
    auto session = findMseSession(id, owner);
    if (!session || !url || !capacity)
        return false;
    u64 epoch = 0;
    {
        platform::MutexLocker lock(session->mutex);
        if (session->closed)
            return false;
        if (session->hlsServer)
            return static_cast<Server*>(session->hlsServer)->url(url, capacity);
        epoch = session->hlsEpoch;
    }
    void* storage = memory::tryAllocate(Pool::Image, sizeof(Server));
    if (!storage)
        return false;
    auto* candidate = constructAt<Server>(storage, session);
    if (!candidate->start()) {
        destroyServer(candidate);
        return false;
    }
    bool result = false;
    bool installed = false;
    {
        platform::MutexLocker lock(session->mutex);
        if (!session->closed && session->hlsEpoch == epoch) {
            auto* server = static_cast<Server*>(session->hlsServer);
            if (server) {
                result = server->url(url, capacity);
            } else if (candidate->url(url, capacity)) {
                session->hlsServer = candidate;
                session->closeHlsServer = destroyServer;
                installed = true;
                result = true;
            }
        }
    }
    if (!installed)
        destroyServer(candidate);
    return result;
}

}
