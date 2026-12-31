#include "media/media_relay.h"

#include "media/hls_playlist.h"
#include "net/mime_type.h"
#include "platform/entropy.h"

#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

namespace mh::media {
namespace {

constexpr usize kMaximumRequest = 8192;
constexpr usize kMaximumPlaylist = 4 * 1024 * 1024;
constexpr usize kPausedOutput = 512 * 1024;
constexpr usize kResumedOutput = 128 * 1024;
constexpr usize kReceiveChunk = 2048;
constexpr usize kMaximumExtension = 5;

bool isPlaylistType(StringView type)
{
    return type.equalsIgnoringAsciiCase("application/vnd.apple.mpegurl") || type.equalsIgnoringAsciiCase("application/x-mpegurl")
        || type.equalsIgnoringAsciiCase("audio/mpegurl") || type.equalsIgnoringAsciiCase("audio/x-mpegurl");
}

StringView extensionOf(const net::Url& url)
{
    const StringView path = url.pathname();
    usize start = path.length();
    while (start > 0 && path.length() - start <= kMaximumExtension) {
        const char letter = path.data()[start - 1];
        if (letter == '.')
            return path.substring(start - 1);
        const bool plain = (letter >= '0' && letter <= '9') || (letter >= 'a' && letter <= 'z') || (letter >= 'A' && letter <= 'Z');
        if (!plain)
            return {};
        --start;
    }
    return {};
}

bool isPrintable(StringView text)
{
    for (usize index = 0; index < text.length(); ++index) {
        const auto letter = static_cast<u8>(text.data()[index]);
        if (letter < 0x20 || letter == 0x7f)
            return false;
    }
    return true;
}

bool makeNonBlocking(int descriptor)
{
    const int flags = fcntl(descriptor, F_GETFL, 0);
    return flags >= 0 && fcntl(descriptor, F_SETFL, flags | O_NONBLOCK) >= 0 && fcntl(descriptor, F_SETFD, FD_CLOEXEC) >= 0;
}

}

class MediaRelay::Connection final : public net::IoHandler, private net::ResourceClient {
public:
    Connection(MediaRelay& relay, int descriptor)
        : m_relay(relay)
        , m_loader(relay.m_network, *this)
        , m_descriptor(descriptor)
    {
        updateInterest();
    }

    ~Connection()
    {
        close();
    }

    bool isClosed() const { return m_descriptor < 0; }

    void onIoReady(bool readable, bool writable, bool failed) override
    {
        if (failed && !readable)
            return close();
        if (readable && !receive())
            return close();
        if (writable)
            flush();
    }

private:
    void close()
    {
        if (isClosed())
            return;
        m_loader.cancel();
        m_relay.m_network.loop.unwatch(m_descriptor);
        ::close(m_descriptor);
        m_descriptor = -1;
        m_relay.connectionClosed();
    }

    void updateInterest()
    {
        m_relay.m_network.loop.watch(m_descriptor, pendingOutput() || m_finished ? net::Interest::ReadWrite : net::Interest::Read, this);
    }

    usize pendingOutput() const { return m_output.size() - m_sent; }

    bool receive()
    {
        char bytes[kReceiveChunk];
        for (;;) {
            const ssize_t count = recv(m_descriptor, bytes, sizeof(bytes), 0);
            if (count < 0 && errno == EINTR)
                continue;
            if (count < 0)
                return errno == EAGAIN || errno == EWOULDBLOCK;
            if (!count)
                return false;
            if (m_requested)
                continue;
            if (m_request.size() + static_cast<usize>(count) > kMaximumRequest)
                return false;
            m_request.append(bytes, static_cast<usize>(count));
            const StringView request(m_request.data(), m_request.size());
            if (request.find("\r\n\r\n") != StringView::kNotFound) {
                m_requested = true;
                serve(request);
            }
        }
    }

    void serve(StringView request)
    {
        const usize lineEnd = request.find("\r\n");
        const StringView line = request.substring(0, lineEnd);
        const usize methodEnd = line.find(' ');
        const usize pathEnd = methodEnd == StringView::kNotFound ? methodEnd : line.find(' ', methodEnd + 1);
        if (pathEnd == StringView::kNotFound)
            return reject("400 Bad Request");
        const StringView method = line.substring(0, methodEnd);
        m_head = method == "HEAD";
        if (!m_head && method != "GET")
            return reject("405 Method Not Allowed");
        const net::Url* const url = m_relay.resource(line.substring(methodEnd + 1, pathEnd - methodEnd - 1));
        if (!url)
            return reject("404 Not Found");
        net::HeaderList headers;
        headers.add("Accept", "*/*");
        const StringView range = rangeOf(request.substring(lineEnd + 2));
        if (!range.isEmpty())
            headers.add("Range", range);
        net::LoadOptions options;
        m_relay.m_owner.prepareMediaRequest(options);
        options.method = m_head ? net::HttpMethod::Head : net::HttpMethod::Get;
        options.headers = &headers;
        options.destination = net::RequestDestination::Media;
        options.cacheMode = net::CacheMode::NoStore;
        options.mode = net::RequestMode::NoCors;
        options.streamingResponse = true;
        if (!m_loader.start(*url, options))
            reject("502 Bad Gateway");
    }

    static StringView rangeOf(StringView headers)
    {
        for (usize position = 0; position < headers.length();) {
            const usize end = min(headers.find('\n', position), headers.length());
            const StringView line = headers.substring(position, end - position);
            const usize colon = line.find(':');
            if (colon != StringView::kNotFound && line.substring(0, colon).equalsIgnoringAsciiCase("range")) {
                const StringView value = line.substring(colon + 1).trimmedAsciiWhitespace();
                return isPrintable(value) ? value : StringView();
            }
            position = end + 1;
        }
        return {};
    }

    void append(StringView text) { m_output.append(reinterpret_cast<const u8*>(text.data()), text.length()); }

    void appendHeader(StringView name, StringView value)
    {
        if (value.isEmpty() || !isPrintable(value))
            return;
        append(name);
        append(": ");
        append(value);
        append("\r\n");
    }

    void reject(StringView status)
    {
        append("HTTP/1.1 ");
        append(status);
        append("\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
        m_answered = true;
        finish();
    }

    void finish()
    {
        m_finished = true;
        updateInterest();
    }

    void onResourceRedirect(const net::Url&, u16) override { }

    void onResourceResponse(const net::Url& url, u16 status, const net::HeaderList& headers) override
    {
        if (!m_relay.m_owner.acceptsMediaFrom(url)) {
            m_refused = true;
            return;
        }
        net::MimeType type;
        const bool typed = net::MimeType::extract(headers, type);
        if (!m_head && status == 200 && ((typed && isPlaylistType(type.essence())) || extensionOf(url).equalsIgnoringAsciiCase(".m3u8"))) {
            m_playlistUrl = url.clone();
            m_readsPlaylist = true;
            return;
        }
        char line[48];
        snprintf(line, sizeof(line), "HTTP/1.1 %u Relayed\r\n", static_cast<unsigned>(status));
        append(StringView::fromCString(line));
        appendHeader("Content-Type", headers.get("content-type"));
        appendHeader("Content-Range", headers.get("content-range"));
        appendHeader("Accept-Ranges", headers.get("accept-ranges"));
        const StringView encoding = headers.get("content-encoding");
        u64 length = 0;
        if ((encoding.isEmpty() || encoding.equalsIgnoringAsciiCase("identity")) && net::parseDecimal(headers.get("content-length"), length))
            appendHeader("Content-Length", headers.get("content-length"));
        append("Cache-Control: no-store\r\nConnection: close\r\n\r\n");
        m_answered = true;
        updateInterest();
    }

    void onResourceData(const u8* data, usize length) override
    {
        if (m_refused)
            return;
        if (m_readsPlaylist) {
            if (length > kMaximumPlaylist - m_playlist.size())
                m_refused = true;
            else
                m_playlist.append(data, length);
            return;
        }
        if (m_sent == m_output.size()) {
            m_output.resize(0);
            m_sent = 0;
        }
        m_output.append(data, length);
        if (!m_paused && pendingOutput() >= kPausedOutput) {
            m_paused = true;
            m_loader.setReadPaused(true);
        }
        updateInterest();
    }

    void onResourceFinished(net::NetError error) override
    {
        if (error == net::NetError::None && m_readsPlaylist && !m_refused)
            sendPlaylist();
        else if (!m_answered)
            reject("502 Bad Gateway");
        else
            finish();
    }

    void sendPlaylist()
    {
        Vector<u8, Pool::Image> body;
        const auto appendAddress = [&](StringView text) {
            net::Url url;
            if (!net::Url::parse(text, &m_playlistUrl, url))
                return false;
            char address[128];
            if (url.scheme() != "http" && url.scheme() != "https") {
                appendPlaylistText(body, text);
                return true;
            }
            if (!m_relay.registerResource(url, address))
                return false;
            appendPlaylistText(body, StringView::fromCString(address));
            return true;
        };
        StringView line;
        for (PlaylistLines lines(StringView(reinterpret_cast<const char*>(m_playlist.data()), m_playlist.size())); lines.next(line);) {
            if (!appendPlaylistLine(body, line, appendAddress))
                return reject("502 Bad Gateway");
            appendPlaylistText(body, "\n");
        }
        char header[192];
        snprintf(header, sizeof(header), "HTTP/1.1 200 OK\r\nContent-Type: application/vnd.apple.mpegurl\r\nContent-Length: %zu\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n", body.size());
        append(StringView::fromCString(header));
        m_output.append(body.data(), body.size());
        m_answered = true;
        finish();
    }

    void flush()
    {
        while (pendingOutput()) {
#if defined(MSG_NOSIGNAL)
            const ssize_t written = send(m_descriptor, m_output.data() + m_sent, pendingOutput(), MSG_NOSIGNAL);
#else
            const ssize_t written = send(m_descriptor, m_output.data() + m_sent, pendingOutput(), 0);
#endif
            if (written < 0 && errno == EINTR)
                continue;
            if (written < 0 && (errno == EAGAIN || errno == EWOULDBLOCK))
                break;
            if (written <= 0)
                return close();
            m_sent += static_cast<usize>(written);
        }
        if (!pendingOutput() && m_finished)
            return close();
        if (m_sent >= kResumedOutput) {
            const usize rest = pendingOutput();
            memmove(m_output.data(), m_output.data() + m_sent, rest);
            m_output.resize(rest);
            m_sent = 0;
        }
        if (m_paused && pendingOutput() <= kResumedOutput) {
            m_paused = false;
            m_loader.setReadPaused(false);
        }
        updateInterest();
    }

    MediaRelay& m_relay;
    net::ResourceLoader m_loader;
    net::Url m_playlistUrl;
    Vector<char, Pool::Image> m_request;
    Vector<u8, Pool::Image> m_output;
    Vector<u8, Pool::Image> m_playlist;
    usize m_sent { 0 };
    int m_descriptor;
    bool m_requested { false };
    bool m_head { false };
    bool m_answered { false };
    bool m_readsPlaylist { false };
    bool m_refused { false };
    bool m_paused { false };
    bool m_finished { false };
};

MediaRelay::MediaRelay(net::NetworkContext& network, Owner& owner)
    : m_network(network)
    , m_owner(owner)
{
}

MediaRelay::~MediaRelay()
{
    if (m_listener >= 0) {
        m_network.loop.unwatch(m_listener);
        ::close(m_listener);
    }
    for (Connection* connection : m_connections) {
        destroyAt(connection);
        memory::deallocate(Pool::Image, connection, sizeof(Connection));
    }
    m_network.loop.cancel(m_sweepTimer);
}

bool MediaRelay::start(const net::Url& source)
{
    u8 random[16];
    if (!platform::fillRandom(random, sizeof(random)))
        return false;
    static constexpr char digits[] = "0123456789abcdef";
    char* cursor = m_prefix;
    *cursor++ = '/';
    for (const u8 byte : random) {
        *cursor++ = digits[byte >> 4];
        *cursor++ = digits[byte & 15];
    }
    *cursor = '/';
    m_listener = socket(AF_INET, SOCK_STREAM, 0);
    if (m_listener < 0)
        return false;
    sockaddr_in local {};
    local.sin_family = AF_INET;
    local.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    socklen_t length = sizeof(local);
    if (!makeNonBlocking(m_listener) || bind(m_listener, reinterpret_cast<sockaddr*>(&local), sizeof(local)) < 0
        || listen(m_listener, 8) < 0 || getsockname(m_listener, reinterpret_cast<sockaddr*>(&local), &length) < 0)
        return false;
    m_port = ntohs(local.sin_port);
    if (!registerResource(source, m_address))
        return false;
    m_network.loop.watch(m_listener, net::Interest::Read, this);
    return true;
}

void MediaRelay::onIoReady(bool, bool, bool)
{
    for (;;) {
        const int descriptor = accept(m_listener, nullptr, nullptr);
        if (descriptor < 0) {
            if (errno == EINTR)
                continue;
            return;
        }
        if (m_connections.size() >= kMaximumConnections || !makeNonBlocking(descriptor)) {
            ::close(descriptor);
            continue;
        }
#if defined(SO_NOSIGPIPE)
        const int enabled = 1;
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &enabled, sizeof(enabled));
#endif
        m_connections.push(constructAt<Connection>(memory::allocate(Pool::Image, sizeof(Connection)), *this, descriptor));
    }
}

void MediaRelay::connectionClosed()
{
    if (!m_sweepTimer.isValid())
        m_sweepTimer = m_network.loop.schedule(0, &sweep, this);
}

void MediaRelay::sweep(void* opaque)
{
    auto* const self = static_cast<MediaRelay*>(opaque);
    self->m_sweepTimer = net::TimerId();
    for (usize index = self->m_connections.size(); index-- > 0;) {
        Connection* const connection = self->m_connections[index];
        if (!connection->isClosed())
            continue;
        self->m_connections.removeUnordered(index);
        destroyAt(connection);
        memory::deallocate(Pool::Image, connection, sizeof(Connection));
    }
}

const net::Url* MediaRelay::resource(StringView path) const
{
    const StringView prefix = StringView::fromCString(m_prefix);
    if (!path.startsWith(prefix))
        return nullptr;
    const StringView name = path.substring(prefix.length());
    u64 index = 0;
    if (!net::parseDecimal(name.substring(0, min(name.find('.'), name.length())), index) || index >= m_resources.size())
        return nullptr;
    return &m_resources[static_cast<usize>(index)].url;
}

bool MediaRelay::registerResource(const net::Url& url, char (&address)[128])
{
    const u32 hash = url.href().hash();
    const u32* const first = m_resourceByHash.find(hash);
    u32 index = first ? *first : kNoResource;
    while (index != kNoResource && m_resources[index].url.href() != url.href())
        index = m_resources[index].nextWithHash;
    if (index == kNoResource) {
        if (m_resources.size() >= kMaximumResources)
            return false;
        index = static_cast<u32>(m_resources.size());
        m_resources.push({ url.clone(), first ? *first : kNoResource });
        m_resourceByHash.set(hash, index);
    }
    const StringView extension = extensionOf(url);
    const int written = snprintf(address, sizeof(address), "http://127.0.0.1:%u%s%u%.*s", static_cast<unsigned>(m_port), m_prefix, index,
        static_cast<int>(extension.length()), extension.data() ? extension.data() : "");
    return written > 0 && static_cast<usize>(written) < sizeof(address);
}

}
