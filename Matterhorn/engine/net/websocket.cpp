#include "net/websocket.h"

#include "base/memory.h"
#include "base/utility.h"
#include "base/utf8.h"
#include "net/authentication.h"
#include "net/cors.h"
#include "net/cookie_jar.h"
#include "net/network_thread.h"
#include "platform/clock.h"
#include "platform/entropy.h"
#include "platform/trace.h"

#include <mbedtls/sha1.h>
#include <pthread.h>
#include "js/js.h"
#include <stdio.h>
#include <string.h>

namespace mh::net {

namespace {

constexpr char kWsGuid[] = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";

usize base64Encode(const u8* src, usize len, char* out)
{
    static constexpr char kTable[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    usize j = 0;
    for (usize i = 0; i < len; i += 3) {
        u32 v = static_cast<u32>(src[i]) << 16;
        if (i + 1 < len) v |= static_cast<u32>(src[i + 1]) << 8;
        if (i + 2 < len) v |= static_cast<u32>(src[i + 2]);
        out[j++] = kTable[(v >> 18) & 0x3F];
        out[j++] = kTable[(v >> 12) & 0x3F];
        out[j++] = (i + 1 < len) ? kTable[(v >> 6) & 0x3F] : '=';
        out[j++] = (i + 2 < len) ? kTable[v & 0x3F] : '=';
    }
    out[j] = '\0';
    return j;
}

char asciiLower(char c)
{
    return (c >= 'A' && c <= 'Z') ? static_cast<char>(c + 32) : c;
}

bool equalsIgnoreCase(StringView a, StringView b)
{
    if (a.length() != b.length())
        return false;
    for (usize i = 0; i < a.length(); ++i) {
        if (asciiLower(a.data()[i]) != asciiLower(b.data()[i]))
            return false;
    }
    return true;
}

StringView trimHttpSpace(StringView s)
{
    usize b = 0;
    usize e = s.length();
    while (b < e && (s.data()[b] == ' ' || s.data()[b] == '\t'))
        ++b;
    while (e > b && (s.data()[e - 1] == ' ' || s.data()[e - 1] == '\t' || s.data()[e - 1] == '\r'))
        --e;
    return StringView(s.data() + b, e - b);
}

bool containsTokenIgnoreCase(StringView value, StringView token)
{
    for (usize start = 0; start < value.length();) {
        usize end = start;
        while (end < value.length() && value[end] != ',')
            ++end;
        if (equalsIgnoreCase(trimHttpSpace(value.substring(start, end - start)), token))
            return true;
        start = end + 1;
    }
    return false;
}

}

WebSocketClient::WebSocketClient(NetworkContext& network, WebSocketDelegate& delegate)
    : m_network(network)
    , m_delegate(delegate)
    , m_tls(network.tls)
    , m_race(network.loop, *this)
{
}

WebSocketClient::~WebSocketClient()
{
    abort();
}

void WebSocketClient::abort()
{
    m_network.loop.cancel(m_closeTimeout);
    m_closeTimeout = {};
    if (m_resolveReq) {
        m_network.resolver.cancel(m_resolveReq);
        m_resolveReq = nullptr;
    }
    m_race.cancel();
    if (m_watching && m_socket.isOpen()) {
        m_network.loop.unwatch(m_socket.descriptor());
        m_watching = false;
    }
    if (m_socket.isOpen())
        m_socket.close();
    m_phase = Phase::Closed;
}

bool WebSocketClient::supports(const Url& url)
{
    StringView scheme = url.scheme();
    if (!equalsIgnoreCase(scheme, StringView("wss", 3)) && !equalsIgnoreCase(scheme, StringView("https", 5))
        && !equalsIgnoreCase(scheme, StringView("ws", 2)) && !equalsIgnoreCase(scheme, StringView("http", 4)))
        return false;
    return !url.hostname().isEmpty();
}

bool WebSocketClient::connect(const Url& url, StringView origin, StringView protocols, StringView cookies, StringView userAgent)
{
    if (m_phase != Phase::Idle || !supports(url))
        return false;

    StringView scheme = url.scheme();
    m_secure = equalsIgnoreCase(scheme, StringView("wss", 3)) || equalsIgnoreCase(scheme, StringView("https", 5));
    StringView hostname = url.hostname();

    u16 port = url.hasPort() ? static_cast<u16>(url.port()) : static_cast<u16>(m_secure ? 443 : 80);

    m_hostname.append(hostname.data(), hostname.length());
    StringView hostView = url.host();
    m_hostHeader.append(hostView.data(), hostView.length());

    StringView pq = url.pathAndQuery();
    if (pq.isEmpty())
        m_pathAndQuery.push('/');
    else
        m_pathAndQuery.append(pq.data(), pq.length());

    if (!origin.isEmpty())
        m_origin.append(origin.data(), origin.length());
    if (!protocols.isEmpty())
        m_protocols.append(protocols.data(), protocols.length());

    u8 keyRandom[16];
    if (!platform::fillRandom(keyRandom, sizeof(keyRandom)))
        return false;
    char secKey[32];
    usize secKeyLen = base64Encode(keyRandom, sizeof(keyRandom), secKey);

    char acceptInput[96];
    memcpy(acceptInput, secKey, secKeyLen);
    memcpy(acceptInput + secKeyLen, kWsGuid, sizeof(kWsGuid) - 1);
    u8 sha1Out[20];
    mbedtls_sha1(reinterpret_cast<const u8*>(acceptInput), secKeyLen + sizeof(kWsGuid) - 1, sha1Out);
    base64Encode(sha1Out, sizeof(sha1Out), m_expectedAccept);

    auto appendStr = [&](const char* s, usize n) {
        m_writeBuf.append(reinterpret_cast<const u8*>(s), n);
    };
    auto appendLit = [&](const char* s) {
        appendStr(s, strlen(s));
    };

    appendLit("GET ");
    appendStr(m_pathAndQuery.data(), m_pathAndQuery.size());
    appendLit(" HTTP/1.1\r\nHost: ");
    appendStr(m_hostHeader.data(), m_hostHeader.size());
    appendLit("\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: ");
    appendStr(secKey, secKeyLen);
    appendLit("\r\n");
    if (!m_origin.isEmpty()) {
        appendLit("Origin: ");
        appendStr(m_origin.data(), m_origin.size());
        appendLit("\r\n");
    }
    if (!m_protocols.isEmpty()) {
        appendLit("Sec-WebSocket-Protocol: ");
        appendStr(m_protocols.data(), m_protocols.size());
        appendLit("\r\n");
    }
    if (!url.username().isEmpty() || !url.password().isEmpty()) {
        Vector<char, Pool::Network> authorization;
        appendBasicAuthorization(url, authorization);
        appendLit("Authorization: ");
        appendStr(authorization.data(), authorization.size());
        appendLit("\r\n");
    }
    if (!cookies.isEmpty()) {
        appendLit("Cookie: ");
        appendStr(cookies.data(), cookies.length());
        appendLit("\r\n");
    }
    if (userAgent.isEmpty())
        userAgent = m_network.userAgent;
    if (!userAgent.isEmpty()) {
        appendLit("User-Agent: ");
        appendStr(userAgent.data(), userAgent.length());
        appendLit("\r\n");
    }
    appendLit("\r\n");

    m_phase = Phase::Resolving;
    m_connectTime = platform::monotonicMilliseconds();
    m_resolveReq = m_network.resolver.resolve(
        StringView(m_hostname.data(), m_hostname.size()),
        port,
        m_network.loop,
        &WebSocketClient::onResolved,
        this);
    if (!m_resolveReq) {
        m_phase = Phase::Closed;
        return false;
    }
    return true;
}

void WebSocketClient::onResolved(void* self, ResolveResult& result)
{
    auto& client = *static_cast<WebSocketClient*>(self);
    client.m_resolveReq = nullptr;
    if (client.m_phase != Phase::Resolving)
        return;
    if (result.error != 0 || result.addresses.isEmpty()) {
        client.failConnection();
        return;
    }
    client.m_phase = Phase::TcpConnecting;
    client.m_addressCount = result.addresses.size();
    client.m_race.start(result.addresses);
}

const char* WebSocketClient::phaseName() const
{
    switch (m_phase) {
    case Phase::Idle: return "idle";
    case Phase::Resolving: return "resolve";
    case Phase::TcpConnecting: return "tcp";
    case Phase::TlsHandshaking: return "tls";
    case Phase::HttpUpgrading: return "upgrade";
    case Phase::Open: return "open";
    case Phase::Closing: return "closing";
    case Phase::Closed: return "closed";
    }
    return "closed";
}

void WebSocketClient::tracePhase(const char* name, u16 code) const
{
    platform::trace::event(name, platform::trace::navigation(),
        "phase=%s code=%u status=%u tls_error=%d address=%zu/%zu elapsed_ms=%llu host=%.*s", phaseName(), code, m_upgradeStatus,
        m_tls.lastError(), m_race.attemptsStarted(), m_addressCount,
        static_cast<unsigned long long>(platform::monotonicMilliseconds() - m_connectTime),
        static_cast<int>(m_hostname.size()), m_hostname.data());
}

void WebSocketClient::onConnectWon(platform::TcpSocket& socket)
{
    m_socket = move(socket);
    if (!m_secure) {
        m_phase = Phase::HttpUpgrading;
        flushWrites();
        if (m_phase != Phase::Closed)
            updateWatch();
        return;
    }
    m_phase = Phase::TlsHandshaking;
    if (!m_tls.begin(m_socket, StringView(m_hostname.data(), m_hostname.size()), StringView(), false)) {
        failConnection();
        return;
    }
    advanceTls();
}

void WebSocketClient::onConnectFailed(bool)
{
    failConnection();
}

void WebSocketClient::onIoReady(bool readable, bool writable, bool failed)
{
    if (m_phase == Phase::Closed)
        return;

    if (m_phase == Phase::TlsHandshaking) {
        if (failed) {
            failConnection();
            return;
        }
        advanceTls();
        return;
    }

    if (failed) {
        failConnection();
        return;
    }

    if (writable && m_writeOffset < m_writeBuf.size())
        flushWrites();
    if (m_phase != Phase::Closed && readable)
        pumpReads();
    if (m_phase != Phase::Closed)
        updateWatch();
}

void WebSocketClient::advanceTls()
{
    TlsStatus st = m_tls.handshake();
    if (st == TlsStatus::Done) {
        m_phase = Phase::HttpUpgrading;
        flushWrites();
        if (m_phase != Phase::Closed)
            updateWatch();
        return;
    }
    if (st == TlsStatus::WantRead) {
        m_network.loop.watch(m_socket.descriptor(), Interest::Read, this);
        m_watching = true;
        return;
    }
    if (st == TlsStatus::WantWrite) {
        m_network.loop.watch(m_socket.descriptor(), Interest::Write, this);
        m_watching = true;
        return;
    }
    failConnection();
}

void WebSocketClient::flushWrites()
{
    usize buffered = m_userBufferedBytes;
    while (m_writeOffset < m_writeBuf.size()) {
        const u8* ptr = m_writeBuf.data() + m_writeOffset;
        usize rem = m_writeBuf.size() - m_writeOffset;
        usize written = 0;

        if (m_secure) {
            TlsIo io = m_tls.write(ptr, rem);
            if (io.status == TlsStatus::Done)
                written = io.bytes;
            else if (io.status == TlsStatus::WantRead || io.status == TlsStatus::WantWrite)
                break;
            else {
                failConnection();
                return;
            }
        } else {
            platform::IoResult io = m_socket.write(ptr, rem);
            if (io.status == platform::IoStatus::Done)
                written = io.bytes;
            else if (io.status == platform::IoStatus::WouldBlock)
                break;
            else {
                failConnection();
                return;
            }
        }

        if (!written)
            break;
        const usize end = m_writeOffset + written;
        while (m_nextPayloadSpan < m_payloadSpans.size()) {
            const PayloadSpan span = m_payloadSpans[m_nextPayloadSpan];
            if (end <= span.begin)
                break;
            m_userBufferedBytes -= min(end, static_cast<usize>(span.end))
                - max(m_writeOffset, static_cast<usize>(span.begin));
            if (end < span.end)
                break;
            ++m_nextPayloadSpan;
        }
        m_writeOffset = end;
    }

    if (m_userBufferedBytes < buffered)
        m_delegate.onWebSocketDrained(buffered - m_userBufferedBytes);
    if (m_writeOffset >= m_writeBuf.size()) {
        m_writeBuf.clear();
        m_writeOffset = 0;
        m_payloadSpans.clear();
        m_nextPayloadSpan = 0;
        if (m_sentClose && m_receivedClose) {
            finishClose(m_peerCloseCode, StringView(m_peerCloseReason.data(), m_peerCloseReason.size()), true);
        }
    }
}

void WebSocketClient::pumpReads()
{
    u8 chunk[8192];
    for (;;) {
        usize got = 0;
        if (m_secure) {
            TlsIo io = m_tls.read(chunk, sizeof(chunk));
            if (io.status == TlsStatus::Done)
                got = io.bytes;
            else if (io.status == TlsStatus::WantRead || io.status == TlsStatus::WantWrite)
                break;
            else if (io.status == TlsStatus::Closed) {
                if (m_receivedClose)
                    finishClose(m_peerCloseCode, StringView(m_peerCloseReason.data(), m_peerCloseReason.size()), true);
                else
                    failConnection();
                return;
            } else {
                failConnection();
                return;
            }
        } else {
            platform::IoResult io = m_socket.read(chunk, sizeof(chunk));
            if (io.status == platform::IoStatus::Done)
                got = io.bytes;
            else if (io.status == platform::IoStatus::WouldBlock)
                break;
            else if (io.status == platform::IoStatus::Closed) {
                if (m_receivedClose)
                    finishClose(m_peerCloseCode, StringView(m_peerCloseReason.data(), m_peerCloseReason.size()), true);
                else
                    failConnection();
                return;
            } else {
                failConnection();
                return;
            }
        }

        if (got == 0)
            break;
        m_readBuf.append(chunk, got);

        if (m_phase == Phase::HttpUpgrading) {
            if (!parseUpgradeResponse())
                return;
        }
        if (m_phase == Phase::Open || m_phase == Phase::Closing) {
            if (!processFrames())
                return;
        }
        if (!m_secure || m_tls.bufferedBytes() == 0)
            break;
    }
}

bool WebSocketClient::parseUpgradeResponse()
{
    usize headerEnd = 0;
    bool foundEnd = false;
    for (usize i = 0; i + 3 < m_readBuf.size(); ++i) {
        if (m_readBuf[i] == '\r' && m_readBuf[i + 1] == '\n' && m_readBuf[i + 2] == '\r' && m_readBuf[i + 3] == '\n') {
            headerEnd = i + 4;
            foundEnd = true;
            break;
        }
    }
    if (!foundEnd) {
        if (m_readBuf.size() > 32768) {
            failConnection();
            return false;
        }
        return true;
    }

    const char* raw = reinterpret_cast<const char*>(m_readBuf.data());
    usize lineEnd = 0;
    while (lineEnd + 1 < headerEnd && !(raw[lineEnd] == '\r' && raw[lineEnd + 1] == '\n'))
        ++lineEnd;

    StringView statusLine(raw, lineEnd);
    if (statusLine.length() >= 12) {
        for (usize index = 9; index < 12 && statusLine[index] >= '0' && statusLine[index] <= '9'; ++index)
            m_upgradeStatus = static_cast<u16>(m_upgradeStatus * 10 + (statusLine[index] - '0'));
    }
    if (statusLine.length() < 12 || memcmp(statusLine.data(), "HTTP/1.1 101", 12) != 0
        || (statusLine.length() > 12 && statusLine[12] != ' ')) {
        failConnection();
        return false;
    }

    bool hasUpgrade = false;
    bool hasConnUpgrade = false;
    bool hasValidAccept = false;
    bool seenAccept = false;
    bool seenProtocol = false;
    Vector<char, Pool::Network> negotiatedProto;

    usize pos = lineEnd + 2;
    while (pos + 2 <= headerEnd - 2) {
        usize nextCrLf = pos;
        while (nextCrLf + 1 < headerEnd && !(raw[nextCrLf] == '\r' && raw[nextCrLf + 1] == '\n'))
            ++nextCrLf;
        StringView line(raw + pos, nextCrLf - pos);
        pos = nextCrLf + 2;

        usize colon = 0;
        while (colon < line.length() && line.data()[colon] != ':')
            ++colon;
        if (colon >= line.length())
            continue;

        StringView name = trimHttpSpace(StringView(line.data(), colon));
        StringView val = trimHttpSpace(StringView(line.data() + colon + 1, line.length() - colon - 1));

        if (equalsIgnoreCase(name, StringView("Upgrade", 7)) && equalsIgnoreCase(val, StringView("websocket", 9)))
            hasUpgrade = true;
        else if (equalsIgnoreCase(name, StringView("Connection", 10)) && containsTokenIgnoreCase(val, StringView("upgrade", 7)))
            hasConnUpgrade = true;
        else if (equalsIgnoreCase(name, StringView("Sec-WebSocket-Accept", 20))) {
            if (seenAccept) {
                failConnection();
                return false;
            }
            seenAccept = true;
            usize expLen = strlen(m_expectedAccept);
            if (val.length() == expLen && memcmp(val.data(), m_expectedAccept, expLen) == 0)
                hasValidAccept = true;
        } else if (equalsIgnoreCase(name, StringView("Sec-WebSocket-Protocol", 22))) {
            bool offered = false;
            const StringView protocols(m_protocols.data(), m_protocols.size());
            for (usize at = 0; at < protocols.length();) {
                usize end = at;
                while (end < protocols.length() && protocols[end] != ',')
                    ++end;
                offered |= !val.isEmpty() && trimHttpSpace(protocols.substring(at, end - at)) == val;
                at = end + 1;
            }
            if (seenProtocol || !offered) {
                failConnection();
                return false;
            }
            seenProtocol = true;
            negotiatedProto.append(val.data(), val.length());
        } else if (equalsIgnoreCase(name, StringView("Set-Cookie", 10))) {
            m_delegate.onWebSocketCookie(val);
        } else if (equalsIgnoreCase(name, StringView("Sec-WebSocket-Extensions", 24))) {
            failConnection();
            return false;
        }
    }

    if (!hasUpgrade || !hasConnUpgrade || !hasValidAccept) {
        failConnection();
        return false;
    }

    usize leftover = m_readBuf.size() - headerEnd;
    if (leftover > 0)
        memmove(m_readBuf.data(), m_readBuf.data() + headerEnd, leftover);
    m_readBuf.resize(leftover);

    m_phase = Phase::Open;
    tracePhase("ws.open", 0);
    m_delegate.onWebSocketOpen(
        StringView(negotiatedProto.data(), negotiatedProto.size()),
        {});
    return m_phase != Phase::Closed;
}

bool WebSocketClient::processFrames()
{
    usize offset = 0;
    while (offset + 2 <= m_readBuf.size()) {
        const u8* p = m_readBuf.data() + offset;
        bool fin = (p[0] & 0x80u) != 0;
        u8 rsv = p[0] & 0x70u;
        u8 opcode = p[0] & 0x0Fu;
        bool masked = (p[1] & 0x80u) != 0;
        u64 payloadLen = p[1] & 0x7Fu;
        usize hdrLen = 2;

        if (rsv != 0 || masked) {
            failConnection(1002);
            return false;
        }

        if (payloadLen == 126) {
            if (offset + 4 > m_readBuf.size())
                break;
            payloadLen = (static_cast<u64>(p[2]) << 8) | p[3];
            hdrLen = 4;
        } else if (payloadLen == 127) {
            if (offset + 10 > m_readBuf.size())
                break;
            payloadLen = 0;
            for (int k = 0; k < 8; ++k)
                payloadLen = (payloadLen << 8) | p[2 + k];
            hdrLen = 10;
        }

        if (payloadLen > kMaxFramePayload) {
            failConnection(1009);
            return false;
        }
        if (offset + hdrLen + payloadLen > m_readBuf.size())
            break;

        u8* payloadPtr = m_readBuf.data() + offset + hdrLen;
        usize plen = static_cast<usize>(payloadLen);
        offset += hdrLen + plen;

        if (opcode >= 0x8) {
            if (!fin || plen > 125) {
                failConnection(1002);
                return false;
            }
            if (opcode == 0x8) {
                if (plen == 1) {
                    failConnection(1002);
                    return false;
                }
                if (plen >= 2) {
                    const u16 code = static_cast<u16>((static_cast<u16>(payloadPtr[0]) << 8) | payloadPtr[1]);
                    if (code < 1000 || code >= 5000 || code == 1004 || code == 1005 || code == 1006
                        || (code >= 1016 && code < 3000)) {
                        failConnection(1002);
                        return false;
                    }
                    if (!isValidUtf8(payloadPtr + 2, plen - 2)) {
                        failConnection(1007);
                        return false;
                    }
                    m_peerCloseCode = code;
                    m_peerCloseReason.append(reinterpret_cast<const char*>(payloadPtr + 2), plen - 2);
                }
                m_receivedClose = true;
                m_phase = Phase::Closing;
                if (!m_sentClose) {
                    m_sentClose = true;
                    if (!enqueueFrame(0x8, payloadPtr, plen))
                        return false;
                }
                m_readBuf.clear();
                flushWrites();
                return m_phase != Phase::Closed;
            }
            if (opcode != 0x9 && opcode != 0xA) {
                failConnection(1002);
                return false;
            }
            if (opcode == 0x9) {
                if (!m_sentClose) {
                    if (!enqueueFrame(0xA, payloadPtr, plen))
                        return false;
                    flushWrites();
                    if (m_phase == Phase::Closed)
                        return false;
                }
            }
            continue;
        }

        if (opcode == 0x0) {
            if (!m_inFragment) {
                failConnection(1002);
                return false;
            }
            if (m_fragmentBuf.size() + plen > kMaxFramePayload) {
                failConnection(1009);
                return false;
            }
            m_fragmentBuf.append(payloadPtr, plen);
            if (fin) {
                m_inFragment = false;
                if (m_fragmentOpcode == 0x1 && !isValidUtf8(m_fragmentBuf.data(), m_fragmentBuf.size())) {
                    failConnection(1007);
                    return false;
                }
                m_delegate.onWebSocketMessage(m_fragmentBuf.data(), m_fragmentBuf.size(), m_fragmentOpcode == 0x2);
                m_fragmentBuf.clear();
                if (m_phase == Phase::Closed)
                    return false;
            }
        } else if (opcode == 0x1 || opcode == 0x2) {
            if (m_inFragment) {
                failConnection(1002);
                return false;
            }
            if (fin) {
                if (opcode == 0x1 && !isValidUtf8(payloadPtr, plen)) {
                    failConnection(1007);
                    return false;
                }
                m_delegate.onWebSocketMessage(payloadPtr, plen, opcode == 0x2);
                if (m_phase == Phase::Closed)
                    return false;
            } else {
                m_inFragment = true;
                m_fragmentOpcode = opcode;
                m_fragmentBuf.clear();
                m_fragmentBuf.append(payloadPtr, plen);
            }
        } else {
            failConnection(1002);
            return false;
        }
    }

    if (offset > 0) {
        usize rem = m_readBuf.size() - offset;
        if (rem > 0)
            memmove(m_readBuf.data(), m_readBuf.data() + offset, rem);
        m_readBuf.resize(rem);
    }
    return true;
}

void WebSocketClient::dropSentBytes()
{
    if (m_writeOffset < m_writeBuf.size() / 2 || !m_writeOffset)
        return;
    const usize remaining = m_writeBuf.size() - m_writeOffset;
    memmove(m_writeBuf.data(), m_writeBuf.data() + m_writeOffset, remaining);
    m_writeBuf.resize(remaining);
    usize kept = 0;
    for (usize index = m_nextPayloadSpan; index < m_payloadSpans.size(); ++index) {
        const PayloadSpan span = m_payloadSpans[index];
        const u32 sent = static_cast<u32>(m_writeOffset);
        m_payloadSpans[kept++] = PayloadSpan { span.begin > sent ? span.begin - sent : 0, span.end - sent };
    }
    m_payloadSpans.resize(kept);
    m_nextPayloadSpan = 0;
    m_writeOffset = 0;
}

bool WebSocketClient::enqueueFrame(u8 opcode, const u8* payload, usize length)
{
    u8 header[14];
    usize hlen = 2;
    header[0] = static_cast<u8>(0x80u | (opcode & 0x0Fu));
    if (length <= 125) {
        header[1] = static_cast<u8>(0x80u | length);
    } else if (length <= 65535) {
        header[1] = 0x80u | 126u;
        header[2] = static_cast<u8>((length >> 8) & 0xFFu);
        header[3] = static_cast<u8>(length & 0xFFu);
        hlen = 4;
    } else {
        header[1] = 0x80u | 127u;
        u64 len64 = length;
        for (int i = 7; i >= 0; --i) {
            header[2 + i] = static_cast<u8>(len64 & 0xFFu);
            len64 >>= 8;
        }
        hlen = 10;
    }

    u8 mask[4];
    if (!platform::fillRandom(mask, sizeof(mask))) {
        failConnection();
        return false;
    }
    memcpy(header + hlen, mask, 4);
    hlen += 4;

    dropSentBytes();
    usize startPos = m_writeBuf.size();
    constexpr usize maximumQueue = kMaxFramePayload + 1024;
    if (length > maximumQueue - hlen || startPos > maximumQueue - hlen - length) {
        failConnection();
        return false;
    }
    m_writeBuf.resize(startPos + hlen + length);
    memcpy(m_writeBuf.data() + startPos, header, hlen);
    u8* dst = m_writeBuf.data() + startPos + hlen;
    for (usize i = 0; i < length; ++i)
        dst[i] = static_cast<u8>(payload[i] ^ mask[i & 3]);
    if ((opcode == 1 || opcode == 2) && length) {
        m_payloadSpans.push(PayloadSpan { static_cast<u32>(startPos + hlen), static_cast<u32>(m_writeBuf.size()) });
        m_userBufferedBytes += length;
    }
    return true;
}

bool WebSocketClient::send(const u8* data, usize length, bool isBinary)
{
    if (m_phase != Phase::Open)
        return false;
    if (length > kMaxFramePayload) {
        failConnection();
        return false;
    }
    if (!enqueueFrame(isBinary ? 0x2 : 0x1, data, length))
        return false;
    if (m_phase == Phase::Open) {
        flushWrites();
        if (m_phase != Phase::Closed)
            updateWatch();
    }
    return true;
}

void WebSocketClient::close(u16 code, StringView reason)
{
    if (m_phase == Phase::Closed || m_sentClose)
        return;

    if (m_phase == Phase::Resolving || m_phase == Phase::TcpConnecting || m_phase == Phase::TlsHandshaking || m_phase == Phase::HttpUpgrading) {
        failConnection();
        return;
    }

    m_sentClose = true;
    m_phase = Phase::Closing;
    u8 closePayload[125];
    usize closeLen = 0;
    if (code != 0) {
        closePayload[0] = static_cast<u8>((code >> 8) & 0xFFu);
        closePayload[1] = static_cast<u8>(code & 0xFFu);
        usize rlen = reason.length() <= 123 ? reason.length() : 123;
        if (rlen > 0)
            memcpy(closePayload + 2, reason.data(), rlen);
        closeLen = 2 + rlen;
    }
    if (!enqueueFrame(0x8, closePayload, closeLen))
        return;
    m_closeTimeout = m_network.loop.schedule(30000, &closeTimedOut, this);
    flushWrites();
    if (m_phase != Phase::Closed)
        updateWatch();
}

void WebSocketClient::closeTimedOut(void* opaque)
{
    static_cast<WebSocketClient*>(opaque)->failConnection();
}

void WebSocketClient::updateWatch()
{
    if (!m_socket.isOpen() || m_phase == Phase::Closed)
        return;
    bool wantWrite = m_writeOffset < m_writeBuf.size();
    Interest interest = wantWrite ? Interest::ReadWrite : Interest::Read;
    m_network.loop.watch(m_socket.descriptor(), interest, this);
    m_watching = true;
}

void WebSocketClient::failConnection(u16 closeCode)
{
    if (m_phase == Phase::Closed)
        return;
    tracePhase("ws.fail", closeCode);
    abort();
    m_delegate.onWebSocketError();
    m_delegate.onWebSocketClose(closeCode, StringView(), false);
}

void WebSocketClient::finishClose(u16 code, StringView reason, bool clean)
{
    if (m_phase == Phase::Closed)
        return;
    tracePhase("ws.close", code);
    abort();
    m_delegate.onWebSocketClose(code, reason, clean);
}


namespace {

struct JsWsSession;

struct RealtimeRegistry {
    js::Context* context { nullptr };
    RealtimeHost* host { nullptr };
    u32 nextId { 1 };
    Vector<JsWsSession*, Pool::Script> sessions;
    RealtimeRegistry* next { nullptr };
};

pthread_mutex_t g_rtMutex = PTHREAD_MUTEX_INITIALIZER;
RealtimeRegistry* g_registries { nullptr };

RealtimeRegistry* findRegistry(js::Context* ctx)
{
    pthread_mutex_lock(&g_rtMutex);
    RealtimeRegistry* found = g_registries;
    while (found && found->context != ctx)
        found = found->next;
    pthread_mutex_unlock(&g_rtMutex);
    return found;
}

struct JsWsSession final : public WebSocketDelegate {
    u32 id { 0 };
    RealtimeRegistry* registry { nullptr };
    NetworkWebSocket client;
    js::Global callback;
    TimerId closeTimer;
    Vector<char, Pool::Network> closeReason;
    u16 closeCode { 1006 };
    bool closeClean { false };
    bool failed { false };

    JsWsSession(RealtimeRegistry* reg, u32 sid, js::Value cb)
        : id(sid)
        , registry(reg)
        , client(reg->host->realtimeNetwork(), *this)
        , callback(cb)
    {
    }

    ~JsWsSession()
    {
        registry->host->realtimeNetwork().loop.cancel(closeTimer);
        client.abort();
    }

    void invoke(int kind, js::Value a, js::Value b, js::Value c)
    {
        if (!registry || !registry->context || js::isUndefined(callback))
            return;
        js::Context* ctx = registry->context;
        js::Value fn = callback;
        js::Value args[4] = { js::newInt32(ctx, kind), a, b, c };
        js::Value ret = js::call(ctx, fn, js::kUndefined, 4, args);
        if (js::isException(ret))
            js::takeException(ctx);
        if (registry && registry->host)
            registry->host->realtimeAfterCallback();
    }

    void onWebSocketOpen(StringView protocol, StringView extensions) override
    {
        js::Scope scope(registry->context);
        js::Context* ctx = registry->context;
        invoke(
            1,
            js::newStringLen(ctx, protocol.data(), protocol.length()),
            js::newStringLen(ctx, extensions.data(), extensions.length()),
            js::kUndefined);
    }

    void onWebSocketMessage(const u8* data, usize length, bool isBinary) override
    {
        js::Scope scope(registry->context);
        js::Context* ctx = registry->context;
        js::Value payload = isBinary
            ? js::newArrayBufferCopy(ctx, data, length)
            : js::newStringLen(ctx, reinterpret_cast<const char*>(data), length);
        invoke(2, payload, js::newBool(ctx, isBinary), js::kUndefined);
    }

    void onWebSocketError() override
    {
        js::Scope scope(registry->context);
        failed = true;
    }

    void onWebSocketClose(u16 code, StringView reason, bool wasClean) override
    {
        js::Scope scope(registry->context);
        if (closeTimer.isValid())
            return;
        closeCode = code;
        closeClean = wasClean;
        if (!reason.isEmpty())
            closeReason.append(reason.data(), reason.length());
        closeTimer = registry->host->realtimeNetwork().loop.schedule(0, &deliverClose, this);
    }

    static void deliverClose(void* opaque)
    {
        auto* session = static_cast<JsWsSession*>(opaque);
        js::Scope scope(session->registry->context);
        auto* reg = session->registry;
        session->closeTimer = {};
        if (session->failed)
            session->invoke(3, js::kUndefined, js::kUndefined, js::kUndefined);
        js::Context* context = reg->context;
        session->invoke(4, js::newUint32(context, session->closeCode),
            js::newStringLen(context, session->closeReason.data(), session->closeReason.size()),
            js::newBool(context, session->closeClean));
        for (usize index = 0; index < reg->sessions.size(); ++index) {
            if (reg->sessions[index] == session) {
                reg->sessions.remove(index);
                break;
            }
        }
        destroyAt(session);
        memory::deallocate(Pool::Script, session, sizeof(JsWsSession));
    }

};

enum WsNativeOp {
    WsResolveUrl = 0,
    WsOpen,
    WsSendText,
    WsSendBinary,
    WsClose,
    WsBufferedAmount,
};

js::Value wsNativeCall(js::Context* ctx, js::Value, int argc, js::Value* argv, int magic)
{
    RealtimeRegistry* reg = findRegistry(ctx);

    switch (static_cast<WsNativeOp>(magic)) {
    case WsResolveUrl: {
        if (argc < 1)
            return js::throwTypeError(ctx, "Missing URL");
        size_t len = 0;
        const char* raw = js::toCStringLen(ctx, &len, argv[0]);
        if (!raw)
            return js::kException;
        Url parsed;
        const Url* base = (reg && reg->host) ? &reg->host->realtimeBaseUrl() : nullptr;
        Url given;
        if (argc > 1) {
            size_t baseLength = 0;
            const char* baseText = js::toCStringLen(ctx, &baseLength, argv[1]);
            if (baseText && Url::parse(StringView(baseText, baseLength), nullptr, given))
                base = &given;
            js::freeCString(ctx, baseText);
        }
        bool ok = Url::parse(StringView(raw, len), (base && base->isValid()) ? base : nullptr, parsed);
        js::freeCString(ctx, raw);
        if (!ok || !parsed.hash().isEmpty())
            return js::throwDOMException(ctx, "SyntaxError", "Invalid WebSocket URL");

        StringView sch = parsed.scheme();
        Vector<char> normalized;
        if (equalsIgnoreCase(sch, StringView("http", 4))) {
            normalized.append("ws", 2);
            normalized.append(parsed.href().data() + 4, parsed.href().length() - 4);
        } else if (equalsIgnoreCase(sch, StringView("https", 5))) {
            normalized.append("wss", 3);
            normalized.append(parsed.href().data() + 5, parsed.href().length() - 5);
        } else if (equalsIgnoreCase(sch, StringView("ws", 2)) || equalsIgnoreCase(sch, StringView("wss", 3))) {
            normalized.append(parsed.href().data(), parsed.href().length());
        } else {
            return js::throwDOMException(ctx, "SyntaxError", "WebSocket URL scheme must be ws, wss, http, or https");
        }
        return js::newStringLen(ctx, normalized.data(), normalized.size());
    }

    case WsOpen: {
        if (!reg || !reg->host || reg->sessions.size() >= 64 || !reg->nextId)
            return js::newUint32(ctx, 0);
        if (argc < 3 || !js::isFunction(ctx, argv[2]))
            return js::throwTypeError(ctx, "Invalid WsOpen arguments");

        size_t urlLen = 0, protoLen = 0;
        const char* urlStr = js::toCStringLen(ctx, &urlLen, argv[0]);
        const char* protoStr = js::toCStringLen(ctx, &protoLen, argv[1]);
        if (!urlStr || !protoStr) {
            js::freeCString(ctx, urlStr);
            js::freeCString(ctx, protoStr);
            return js::kException;
        }

        Url target;
        bool parsedOk = Url::parse(StringView(urlStr, urlLen), nullptr, target);
        js::freeCString(ctx, urlStr);
        if (!parsedOk) {
            js::freeCString(ctx, protoStr);
            return js::throwDOMException(ctx, "SyntaxError", "Invalid WebSocket URL");
        }

        if (reg->host->realtimeUpgradesInsecure() && target.scheme() == "ws" && !isPotentiallyTrustworthy(target))
            target.set(UrlPart::Protocol, "wss");

        if (reg->host->realtimeOriginUrl().scheme() == "https" && target.scheme() == "ws" && !isPotentiallyTrustworthy(target)) {
            js::freeCString(ctx, protoStr);
            return js::throwDOMException(ctx, "SecurityError", "An insecure WebSocket cannot be opened from a secure document");
        }

        Vector<char, Pool::Network> originSerialized;
        if (reg->host->realtimeOpaqueOrigin())
            originSerialized.append("null", 4);
        else
            serializeOrigin(reg->host->realtimeOriginUrl(), originSerialized);

        u32 sid = reg->nextId++;
        auto* sess = constructAt<JsWsSession>(
            memory::allocate(Pool::Script, sizeof(JsWsSession)),
            reg,
            sid,
            argv[2]);
        reg->sessions.push(sess);

        bool started = sess->client.connect(
            target,
            StringView(originSerialized.data(), originSerialized.size()),
            StringView(protoStr, protoLen),
            reg->host->realtimeTopOrigin(),
            reg->host->realtimeCrossSiteCookies(),
            reg->host->realtimeLoadGroup());
        js::freeCString(ctx, protoStr);
        if (!started) {
            for (usize i = 0; i < reg->sessions.size(); ++i) {
                if (reg->sessions[i] == sess) {
                    reg->sessions.remove(i);
                    break;
                }
            }
            destroyAt(sess);
            memory::deallocate(Pool::Script, sess, sizeof(JsWsSession));
            return js::newUint32(ctx, 0);
        }
        return js::newUint32(ctx, sid);
    }

    case WsSendText: {
        if (!reg || argc < 2)
            return js::newBool(ctx, false);
        uint32_t sid = 0;
        size_t len = 0;
        if (js::toUint32(ctx, &sid, argv[0]) < 0)
            return js::kException;
        const char* str = js::toCStringLen(ctx, &len, argv[1]);
        if (!str)
            return js::kException;
        bool sent = false;
        for (usize i = 0; i < reg->sessions.size(); ++i) {
            if (reg->sessions[i]->id == sid) {
                sent = reg->sessions[i]->client.send(reinterpret_cast<const u8*>(str), len, false);
                break;
            }
        }
        js::freeCString(ctx, str);
        return js::newBool(ctx, sent);
    }

    case WsSendBinary: {
        if (!reg || argc < 2)
            return js::newBool(ctx, false);
        uint32_t sid = 0;
        if (js::toUint32(ctx, &sid, argv[0]) < 0)
            return js::kException;
        size_t len = 0;
        uint8_t* ptr = js::arrayBufferBytes(ctx, &len, argv[1]);
        js::Value pinnedBuf = js::kUndefined;
        if (!ptr) {
            if (js::hasException(ctx))
                js::takeException(ctx);
            size_t off = 0, blen = 0, bpe = 0;
            pinnedBuf = js::typedArrayBuffer(ctx, argv[1], &off, &blen, &bpe);
            if (!js::isException(pinnedBuf)) {
                size_t total = 0;
                uint8_t* base = js::arrayBufferBytes(ctx, &total, pinnedBuf);
                if (base && off <= total && blen <= total - off) {
                    ptr = base + off;
                    len = blen;
                }
            } else {
                js::takeException(ctx);
                pinnedBuf = js::kUndefined;
            }
        }
        bool sent = false;
        if (ptr) {
            for (usize i = 0; i < reg->sessions.size(); ++i) {
                if (reg->sessions[i]->id == sid) {
                    sent = reg->sessions[i]->client.send(ptr, len, true);
                    break;
                }
            }
        }
        return js::newBool(ctx, sent);
    }

    case WsClose: {
        if (!reg || argc < 3)
            return js::kUndefined;
        uint32_t sid = 0, code = 0;
        if (js::toUint32(ctx, &sid, argv[0]) < 0 || js::toUint32(ctx, &code, argv[1]) < 0)
            return js::kException;
        size_t rlen = 0;
        const char* reason = js::toCStringLen(ctx, &rlen, argv[2]);
        for (usize i = 0; i < reg->sessions.size(); ++i) {
            if (reg->sessions[i]->id == sid) {
                reg->sessions[i]->client.close(static_cast<u16>(code), StringView(reason ? reason : "", rlen));
                break;
            }
        }
        js::freeCString(ctx, reason);
        return js::kUndefined;
    }

    case WsBufferedAmount: {
        if (!reg || argc < 1)
            return js::newUint32(ctx, 0);
        uint32_t sid = 0;
        if (js::toUint32(ctx, &sid, argv[0]) < 0)
            return js::kException;
        for (usize i = 0; i < reg->sessions.size(); ++i) {
            if (reg->sessions[i]->id == sid)
                return js::newFloat64(ctx, reg->sessions[i]->client.bufferedAmount());
        }
        return js::newUint32(ctx, 0);
    }
    }

    return js::kUndefined;
}

const char kRealtimeJs[] =
#include "net/realtime_prelude.inc"
    ;

constexpr const char* kWsOpNames[] = {
    "resolveUrl",
    "open",
    "sendText",
    "sendBinary",
    "close",
    "bufferedAmount",
};

}

bool installRealtimeApis(js::Context* context, RealtimeHost* host, js::Value eventStreamFetch)
{
    if (!context)
        return false;

    if (host) {
        if (RealtimeRegistry* existing = findRegistry(context)) {
            existing->host = host;
        } else {
            auto* reg = constructAt<RealtimeRegistry>(memory::allocate(Pool::Script, sizeof(RealtimeRegistry)));
            reg->context = context;
            reg->host = host;
            pthread_mutex_lock(&g_rtMutex);
            reg->next = g_registries;
            g_registries = reg;
            pthread_mutex_unlock(&g_rtMutex);
        }
    }

    js::Value nativeObj = js::newObject(context);
    for (int i = 0; i < static_cast<int>(sizeof(kWsOpNames) / sizeof(kWsOpNames[0])); ++i) {
        js::setProperty(
            context,
            nativeObj,
            kWsOpNames[i],
            js::newFunctionMagic(context, &wsNativeCall, kWsOpNames[i], 0, i));
    }

    js::Value initFn = js::evaluate(context, kRealtimeJs, sizeof(kRealtimeJs) - 1, "<realtime-apis>", true);
    if (js::isException(initFn)) {
        js::takeException(context);
        return false;
    }

    js::Value arguments[] { nativeObj, eventStreamFetch };
    js::Value res = js::call(context, initFn, js::kUndefined, 2, arguments);
    if (js::isException(res)) {
        js::takeException(context);
        return false;
    }
    return true;
}

void cleanupRealtimeApis(js::Context* context)
{
    if (!context)
        return;

    RealtimeRegistry* victim = nullptr;
    pthread_mutex_lock(&g_rtMutex);
    for (RealtimeRegistry** link = &g_registries; *link; link = &(*link)->next) {
        if ((*link)->context == context) {
            victim = *link;
            *link = victim->next;
            break;
        }
    }
    pthread_mutex_unlock(&g_rtMutex);

    if (victim) {
        for (usize i = 0; i < victim->sessions.size(); ++i) {
            JsWsSession* s = victim->sessions[i];
            destroyAt(s);
            memory::deallocate(Pool::Script, s, sizeof(JsWsSession));
        }
        victim->sessions.clear();
        destroyAt(victim);
        memory::deallocate(Pool::Script, victim, sizeof(RealtimeRegistry));
    }
}

}
