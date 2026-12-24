#include "net/websocket.h"

#include "base/memory.h"
#include "base/utility.h"
#include "base/utf8.h"
#include "net/cors.h"
#include "net/cookie_jar.h"
#include "net/network_thread.h"
#include "platform/clock.h"
#include "platform/entropy.h"
#include "platform/trace.h"

#include <mbedtls/sha1.h>
#include <pthread.h>
#include <quickjs.h>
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

bool WebSocketClient::connect(const Url& url, StringView origin, StringView protocols)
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
    if (!m_network.userAgent.isEmpty()) {
        appendLit("User-Agent: ");
        appendStr(m_network.userAgent.data(), m_network.userAgent.length());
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
        abort();
        m_delegate.onWebSocketClose(1006, StringView(), false);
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
    JSContext* context { nullptr };
    RealtimeHost* host { nullptr };
    u32 nextId { 1 };
    Vector<JsWsSession*, Pool::Script> sessions;
};

constexpr usize kMaxRealtimeContexts = 32;
pthread_mutex_t g_rtMutex = PTHREAD_MUTEX_INITIALIZER;
RealtimeRegistry* g_registries[kMaxRealtimeContexts] {};

RealtimeRegistry* findRegistry(JSContext* ctx)
{
    pthread_mutex_lock(&g_rtMutex);
    RealtimeRegistry* found = nullptr;
    for (usize i = 0; i < kMaxRealtimeContexts; ++i) {
        if (g_registries[i] && g_registries[i]->context == ctx) {
            found = g_registries[i];
            break;
        }
    }
    pthread_mutex_unlock(&g_rtMutex);
    return found;
}

struct JsWsSession final : public WebSocketDelegate {
    u32 id { 0 };
    RealtimeRegistry* registry { nullptr };
    NetworkWebSocket client;
    JSValue callback { JS_UNDEFINED };
    TimerId closeTimer;
    Vector<char, Pool::Network> closeReason;
    u16 closeCode { 1006 };
    bool closeClean { false };
    bool failed { false };

    JsWsSession(RealtimeRegistry* reg, u32 sid, JSValue cb)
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
        if (registry && registry->context && !JS_IsUndefined(callback))
            JS_FreeValue(registry->context, callback);
    }

    void invoke(int kind, JSValue a, JSValue b, JSValue c)
    {
        if (!registry || !registry->context || JS_IsUndefined(callback)) {
            if (registry && registry->context) {
                JS_FreeValue(registry->context, a);
                JS_FreeValue(registry->context, b);
                JS_FreeValue(registry->context, c);
            }
            return;
        }
        JSContext* ctx = registry->context;
        JSValue fn = JS_DupValue(ctx, callback);
        JSValue args[4] = { JS_NewInt32(ctx, kind), a, b, c };
        JSValue ret = JS_Call(ctx, fn, JS_UNDEFINED, 4, args);
        JS_FreeValue(ctx, fn);
        for (int i = 0; i < 4; ++i)
            JS_FreeValue(ctx, args[i]);
        if (JS_IsException(ret))
            JS_FreeValue(ctx, JS_GetException(ctx));
        JS_FreeValue(ctx, ret);
        if (registry && registry->host)
            registry->host->realtimeAfterCallback();
    }

    void onWebSocketOpen(StringView protocol, StringView extensions) override
    {
        JSContext* ctx = registry->context;
        invoke(
            1,
            JS_NewStringLen(ctx, protocol.data(), protocol.length()),
            JS_NewStringLen(ctx, extensions.data(), extensions.length()),
            JS_UNDEFINED);
    }

    void onWebSocketMessage(const u8* data, usize length, bool isBinary) override
    {
        JSContext* ctx = registry->context;
        JSValue payload = isBinary
            ? JS_NewArrayBufferCopy(ctx, data, length)
            : JS_NewStringLen(ctx, reinterpret_cast<const char*>(data), length);
        invoke(2, payload, JS_NewBool(ctx, isBinary), JS_UNDEFINED);
    }

    void onWebSocketError() override
    {
        failed = true;
    }

    void onWebSocketClose(u16 code, StringView reason, bool wasClean) override
    {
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
        auto* reg = session->registry;
        session->closeTimer = {};
        if (session->failed)
            session->invoke(3, JS_UNDEFINED, JS_UNDEFINED, JS_UNDEFINED);
        JSContext* context = reg->context;
        session->invoke(4, JS_NewUint32(context, session->closeCode),
            JS_NewStringLen(context, session->closeReason.data(), session->closeReason.size()),
            JS_NewBool(context, session->closeClean));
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

JSValue wsNativeCall(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv, int magic)
{
    RealtimeRegistry* reg = findRegistry(ctx);

    switch (static_cast<WsNativeOp>(magic)) {
    case WsResolveUrl: {
        if (argc < 1)
            return JS_ThrowTypeError(ctx, "Missing URL");
        size_t len = 0;
        const char* raw = JS_ToCStringLen(ctx, &len, argv[0]);
        if (!raw)
            return JS_EXCEPTION;
        Url parsed;
        const Url* base = (reg && reg->host) ? &reg->host->realtimeBaseUrl() : nullptr;
        bool ok = Url::parse(StringView(raw, len), (base && base->isValid()) ? base : nullptr, parsed);
        JS_FreeCString(ctx, raw);
        if (!ok || !parsed.hash().isEmpty())
            return JS_ThrowDOMException(ctx, "SyntaxError", "Invalid WebSocket URL");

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
            return JS_ThrowDOMException(ctx, "SyntaxError", "WebSocket URL scheme must be ws, wss, http, or https");
        }
        return JS_NewStringLen(ctx, normalized.data(), normalized.size());
    }

    case WsOpen: {
        if (!reg || !reg->host || reg->sessions.size() >= 64 || !reg->nextId)
            return JS_NewUint32(ctx, 0);
        if (argc < 3 || !JS_IsFunction(ctx, argv[2]))
            return JS_ThrowTypeError(ctx, "Invalid WsOpen arguments");

        size_t urlLen = 0, protoLen = 0;
        const char* urlStr = JS_ToCStringLen(ctx, &urlLen, argv[0]);
        const char* protoStr = JS_ToCStringLen(ctx, &protoLen, argv[1]);
        if (!urlStr || !protoStr) {
            JS_FreeCString(ctx, urlStr);
            JS_FreeCString(ctx, protoStr);
            return JS_EXCEPTION;
        }

        Url target;
        bool parsedOk = Url::parse(StringView(urlStr, urlLen), nullptr, target);
        JS_FreeCString(ctx, urlStr);
        if (!parsedOk) {
            JS_FreeCString(ctx, protoStr);
            return JS_ThrowDOMException(ctx, "SyntaxError", "Invalid WebSocket URL");
        }

        if (reg->host->realtimeOriginUrl().scheme() == "https" && target.scheme() == "ws" && !isPotentiallyTrustworthy(target)) {
            JS_FreeCString(ctx, protoStr);
            return JS_ThrowDOMException(ctx, "SecurityError", "An insecure WebSocket cannot be opened from a secure document");
        }

        Vector<char, Pool::Network> originSerialized;
        serializeOrigin(reg->host->realtimeOriginUrl(), originSerialized);

        u32 sid = reg->nextId++;
        auto* sess = constructAt<JsWsSession>(
            memory::allocate(Pool::Script, sizeof(JsWsSession)),
            reg,
            sid,
            JS_DupValue(ctx, argv[2]));
        reg->sessions.push(sess);

        bool started = sess->client.connect(
            target,
            StringView(originSerialized.data(), originSerialized.size()),
            StringView(protoStr, protoLen));
        JS_FreeCString(ctx, protoStr);
        if (!started) {
            for (usize i = 0; i < reg->sessions.size(); ++i) {
                if (reg->sessions[i] == sess) {
                    reg->sessions.remove(i);
                    break;
                }
            }
            destroyAt(sess);
            memory::deallocate(Pool::Script, sess, sizeof(JsWsSession));
            return JS_NewUint32(ctx, 0);
        }
        return JS_NewUint32(ctx, sid);
    }

    case WsSendText: {
        if (!reg || argc < 2)
            return JS_NewBool(ctx, false);
        uint32_t sid = 0;
        size_t len = 0;
        if (JS_ToUint32(ctx, &sid, argv[0]) < 0)
            return JS_EXCEPTION;
        const char* str = JS_ToCStringLen(ctx, &len, argv[1]);
        if (!str)
            return JS_EXCEPTION;
        bool sent = false;
        for (usize i = 0; i < reg->sessions.size(); ++i) {
            if (reg->sessions[i]->id == sid) {
                sent = reg->sessions[i]->client.send(reinterpret_cast<const u8*>(str), len, false);
                break;
            }
        }
        JS_FreeCString(ctx, str);
        return JS_NewBool(ctx, sent);
    }

    case WsSendBinary: {
        if (!reg || argc < 2)
            return JS_NewBool(ctx, false);
        uint32_t sid = 0;
        if (JS_ToUint32(ctx, &sid, argv[0]) < 0)
            return JS_EXCEPTION;
        size_t len = 0;
        uint8_t* ptr = JS_GetArrayBuffer(ctx, &len, argv[1]);
        JSValue pinnedBuf = JS_UNDEFINED;
        if (!ptr) {
            if (JS_HasException(ctx))
                JS_FreeValue(ctx, JS_GetException(ctx));
            size_t off = 0, blen = 0, bpe = 0;
            pinnedBuf = JS_GetTypedArrayBuffer(ctx, argv[1], &off, &blen, &bpe);
            if (!JS_IsException(pinnedBuf)) {
                size_t total = 0;
                uint8_t* base = JS_GetArrayBuffer(ctx, &total, pinnedBuf);
                if (base && off <= total && blen <= total - off) {
                    ptr = base + off;
                    len = blen;
                }
            } else {
                JS_FreeValue(ctx, JS_GetException(ctx));
                pinnedBuf = JS_UNDEFINED;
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
        JS_FreeValue(ctx, pinnedBuf);
        return JS_NewBool(ctx, sent);
    }

    case WsClose: {
        if (!reg || argc < 3)
            return JS_UNDEFINED;
        uint32_t sid = 0, code = 0;
        if (JS_ToUint32(ctx, &sid, argv[0]) < 0 || JS_ToUint32(ctx, &code, argv[1]) < 0)
            return JS_EXCEPTION;
        size_t rlen = 0;
        const char* reason = JS_ToCStringLen(ctx, &rlen, argv[2]);
        for (usize i = 0; i < reg->sessions.size(); ++i) {
            if (reg->sessions[i]->id == sid) {
                reg->sessions[i]->client.close(static_cast<u16>(code), StringView(reason ? reason : "", rlen));
                break;
            }
        }
        JS_FreeCString(ctx, reason);
        return JS_UNDEFINED;
    }

    case WsBufferedAmount: {
        if (!reg || argc < 1)
            return JS_NewUint32(ctx, 0);
        uint32_t sid = 0;
        if (JS_ToUint32(ctx, &sid, argv[0]) < 0)
            return JS_EXCEPTION;
        for (usize i = 0; i < reg->sessions.size(); ++i) {
            if (reg->sessions[i]->id == sid)
                return JS_NewUint64(ctx, reg->sessions[i]->client.bufferedAmount());
        }
        return JS_NewUint32(ctx, 0);
    }
    }

    return JS_UNDEFINED;
}

const char kRealtimeJs[] = R"JS(
(function(W, { fetchEventStream, serializeMessage, dispatchTrusted }) {
    const BaseEventTarget = globalThis.EventTarget;
    const BaseEvent = globalThis.Event;
    const BaseMessageEvent = globalThis.MessageEvent;

    function addHandlerProp(proto, name) {
        const key = Symbol('on' + name);
        Object.defineProperty(proto, 'on' + name, {
            configurable: true,
            enumerable: true,
            get() { return this[key] || null; },
            set(fn) {
                if (this[key])
                    this.removeEventListener(name, this[key]);
                if (typeof fn === 'function' || (fn && typeof fn === 'object')) {
                    this[key] = fn;
                    this.addEventListener(name, fn);
                } else {
                    this[key] = null;
                }
            }
        });
    }

    class CloseEvent extends BaseEvent {
        constructor(type, init = {}) {
            super(type, init);
            this._wasClean = Boolean(init.wasClean);
            this._code = init.code !== undefined ? (Number(init.code) & 0xffff) : 0;
            this._reason = init.reason !== undefined ? String(init.reason) : '';
        }
        get wasClean() { return this._wasClean; }
        get code() { return this._code; }
        get reason() { return this._reason; }
    }
    Object.defineProperty(CloseEvent.prototype, Symbol.toStringTag, { value: 'CloseEvent', configurable: true });

    const webSocketStates = new WeakMap();

    class WebSocket extends BaseEventTarget {
        constructor(url, protocols = []) {
            super();
            if (arguments.length < 1)
                throw new TypeError("Failed to construct 'WebSocket': 1 argument required");

            const resolvedUrl = W.resolveUrl(String(url));
            const protoList = typeof protocols === 'string' ? [protocols] : Array.from(protocols);
            const seen = new Set();
            for (const p of protoList) {
                const s = String(p);
                if (!/^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$/.test(s) || seen.has(s))
                    throw new DOMException('Invalid WebSocket subprotocol: ' + s, 'SyntaxError');
                seen.add(s);
            }

            const st = {
                url: resolvedUrl,
                readyState: 0,
                protocol: '',
                extensions: '',
                binaryType: 'blob',
                localBuffered: 0,
                id: 0
            };
            webSocketStates.set(this, st);

            const sid = W.open(resolvedUrl, Array.from(seen).join(', '), (kind, a, b, c) => {
                if (kind === 1) {
                    st.readyState = 1;
                    st.protocol = a || '';
                    st.extensions = b || '';
                    dispatchTrusted(this, new BaseEvent('open'));
                } else if (kind === 2) {
                    if (st.readyState !== 1)
                        return;
                    let data = a;
                    if (b && st.binaryType === 'blob' && typeof Blob === 'function')
                        data = new Blob([a]);
                    let origin = '';
                    try { origin = new URL(st.url).origin; } catch (_) {}
                    dispatchTrusted(this, new BaseMessageEvent('message', { data, origin }));
                } else if (kind === 3) {
                    st.readyState = 3;
                    dispatchTrusted(this, new BaseEvent('error'));
                } else if (kind === 4) {
                    st.readyState = 3;
                    st.localBuffered += W.bufferedAmount(st.id);
                    st.id = 0;
                    dispatchTrusted(this, new CloseEvent('close', { code: a, reason: b, wasClean: c }));
                }
            });

            if (!sid) {
                setTimeout(() => {
                    if (st.readyState === 3) return;
                    st.readyState = 3;
                    dispatchTrusted(this, new BaseEvent('error'));
                    dispatchTrusted(this, new CloseEvent('close', { code: 1006, reason: '', wasClean: false }));
                }, 0);
            } else {
                st.id = sid;
            }
        }

        get url() { return webSocketStates.get(this).url; }
        get readyState() { return webSocketStates.get(this).readyState; }
        get bufferedAmount() {
            const st = webSocketStates.get(this);
            return st.localBuffered + (st.id ? W.bufferedAmount(st.id) : 0);
        }
        get extensions() { return webSocketStates.get(this).extensions; }
        get protocol() { return webSocketStates.get(this).protocol; }
        get binaryType() { return webSocketStates.get(this).binaryType; }
        set binaryType(val) {
            if (val === 'blob' || val === 'arraybuffer')
                webSocketStates.get(this).binaryType = val;
        }

        send(data) {
            const st = webSocketStates.get(this);
            if (st.readyState === 0)
                throw new DOMException('WebSocket is still in CONNECTING state', 'InvalidStateError');
            const open = st.readyState === 1 && st.id;
            const message = serializeMessage(data, open);
            if (!open) {
                st.localBuffered += message;
                return;
            }
            if (typeof message === 'string')
                W.sendText(st.id, message);
            else
                W.sendBinary(st.id, message);
        }

        close(code, reason) {
            const st = webSocketStates.get(this);
            let closeCode = 0;
            if (code !== undefined) {
                const n = Number(code);
                if (!Number.isInteger(n) || (n !== 1000 && (n < 3000 || n > 4999)))
                    throw new DOMException('Invalid WebSocket close code: ' + code, 'InvalidAccessError');
                closeCode = n;
            }
            let reasonStr = '';
            if (reason !== undefined) {
                reasonStr = String(reason).toWellFormed();
                if (new TextEncoder().encode(reasonStr).byteLength > 123)
                    throw new DOMException('WebSocket close reason exceeds 123 UTF-8 bytes', 'SyntaxError');
            }
            if (st.readyState === 2 || st.readyState === 3)
                return;
            st.readyState = 2;
            if (st.id)
                W.close(st.id, closeCode, reasonStr);
        }
    }

    for (const [k, v] of [['CONNECTING', 0], ['OPEN', 1], ['CLOSING', 2], ['CLOSED', 3]]) {
        Object.defineProperty(WebSocket, k, { value: v, enumerable: true });
        Object.defineProperty(WebSocket.prototype, k, { value: v, enumerable: true });
    }
    addHandlerProp(WebSocket.prototype, 'open');
    addHandlerProp(WebSocket.prototype, 'message');
    addHandlerProp(WebSocket.prototype, 'error');
    addHandlerProp(WebSocket.prototype, 'close');
    Object.defineProperty(WebSocket.prototype, Symbol.toStringTag, { value: 'WebSocket', configurable: true });

    const eventSourceStates = new WeakMap();
    const enqueueEventTask = globalThis.setTimeout;
    const waitForEventTask = () => new Promise(resolve => enqueueEventTask(resolve, 0));

    class EventSource extends BaseEventTarget {
        constructor(url, eventSourceInitDict = {}) {
            super();
            if (arguments.length < 1)
                throw new TypeError("Failed to construct 'EventSource': 1 argument required");
            let parsed;
            try {
                parsed = new URL(String(url), globalThis.location ? globalThis.location.href : undefined);
            } catch (_) {
                throw new DOMException('Invalid EventSource URL', 'SyntaxError');
            }

            const st = {
                url: parsed.href,
                withCredentials: Boolean(eventSourceInitDict && eventSourceInitDict.withCredentials),
                readyState: 0,
                retryMs: 3000,
                lastEventId: '',
                abortCtrl: null,
                reconnectTimer: 0
            };
            eventSourceStates.set(this, st);
            this.#connect();
        }

        get url() { return eventSourceStates.get(this).url; }
        get withCredentials() { return eventSourceStates.get(this).withCredentials; }
        get readyState() { return eventSourceStates.get(this).readyState; }

        close() {
            const st = eventSourceStates.get(this);
            st.readyState = 2;
            if (st.reconnectTimer) {
                clearTimeout(st.reconnectTimer);
                st.reconnectTimer = 0;
            }
            if (st.abortCtrl) {
                try { st.abortCtrl.abort(); } catch (_) {}
                st.abortCtrl = null;
            }
        }

        async #connect() {
            const st = eventSourceStates.get(this);
            if (st.readyState === 2 || typeof fetchEventStream !== 'function')
                return;

            const ctrl = typeof AbortController === 'function' ? new AbortController() : null;
            st.abortCtrl = ctrl;
            try {
                const resp = await fetchEventStream(st.url, {
                    method: 'GET',
                    headers: { Accept: 'text/event-stream' },
                    cache: 'no-store',
                    credentials: st.withCredentials ? 'include' : 'same-origin',
                    signal: ctrl ? ctrl.signal : undefined
                }, st.lastEventId);
                await waitForEventTask();
                if (st.readyState === 2)
                    return;

                const ct = (resp.headers && resp.headers.get('content-type')) || '';
                if (resp.status !== 200 || ct.toLowerCase().split(';')[0].trim() !== 'text/event-stream') {
                    this.close();
                    dispatchTrusted(this, new BaseEvent('error'));
                    return;
                }

                st.readyState = 1;
                dispatchTrusted(this, new BaseEvent('open'));
                if (st.readyState === 2)
                    return;
                const finalOrigin = new URL(resp.url || st.url).origin;
                const decoder = new TextDecoder('utf-8');
                let buffer = '';
                let eventType = '';
                let dataLines = [];
                let dataBlocks = [];
                let dataLength = 0;
                const maxEventLength = 8 * 1024 * 1024;
                let lastEventId = st.lastEventId;
                let scan = 0;
                let skipLF = false;

                const processLines = async () => {
                    let start = 0;
                    while (scan < buffer.length && st.readyState !== 2) {
                        const code = buffer.charCodeAt(scan);
                        if (skipLF) {
                            skipLF = false;
                            if (code === 10) {
                                start = ++scan;
                                continue;
                            }
                        }
                        if (code !== 13 && code !== 10) {
                            ++scan;
                            continue;
                        }
                        skipLF = code === 13;
                        const message = handleLine(buffer.slice(start, scan));
                        start = ++scan;
                        if (message) {
                            await waitForEventTask();
                            if (st.readyState === 1)
                                dispatchTrusted(this, message);
                        }
                    }
                    buffer = buffer.slice(start);
                    scan -= start;
                    if (buffer.length > maxEventLength)
                        throw new RangeError('EventSource field exceeds the buffer quota');
                };

                const handleLine = line => {
                    if (line === '') {
                        st.lastEventId = lastEventId;
                        const type = eventType || 'message';
                        eventType = '';
                        if (!dataLength)
                            return;
                        if (dataLines.length)
                            dataBlocks.push(dataLines.join('\n'));
                        const data = dataBlocks.join('\n');
                        dataBlocks = [];
                        dataLines = [];
                        dataLength = 0;
                        return new BaseMessageEvent(type, { data, origin: finalOrigin, lastEventId: st.lastEventId });
                    }
                    if (line[0] === ':')
                        return;
                    const colon = line.indexOf(':');
                    let field = colon === -1 ? line : line.slice(0, colon);
                    let value = colon === -1 ? '' : line.slice(colon + 1);
                    if (value[0] === ' ')
                        value = value.slice(1);

                    if (field === 'event') {
                        eventType = value;
                    } else if (field === 'data') {
                        dataLength += value.length + 1;
                        if (dataLength > maxEventLength)
                            throw new RangeError('EventSource message exceeds the buffer quota');
                        dataLines.push(value);
                        if (dataLines.length === 128) {
                            dataBlocks.push(dataLines.join('\n'));
                            dataLines = [];
                        }
                    } else if (field === 'id') {
                        if (!value.includes('\0'))
                            lastEventId = value;
                    } else if (field === 'retry') {
                        if (/^\d+$/.test(value))
                            st.retryMs = Math.min(2147483647, Number(value));
                    }
                };

                if (resp.body && typeof resp.body.getReader === 'function') {
                    const reader = resp.body.getReader();
                    try {
                        for (;;) {
                            const { value, done } = await reader.read();
                            if (st.readyState === 2)
                                return;
                            buffer += done ? decoder.decode() : decoder.decode(value, { stream: true });
                            await processLines();
                            if (done)
                                break;
                        }
                    } finally {
                        reader.releaseLock();
                    }
                } else {
                    buffer = await resp.text();
                    await processLines();
                }
            } catch (_) {
                if (ctrl)
                    ctrl.abort();
                if (st.readyState === 2)
                    return;
            } finally {
                if (st.abortCtrl === ctrl) st.abortCtrl = null;
            }

            if (st.readyState === 2)
                return;
            await waitForEventTask();
            if (st.readyState === 2)
                return;
            st.readyState = 0;
            dispatchTrusted(this, new BaseEvent('error'));
            if (st.readyState === 2)
                return;
            st.reconnectTimer = setTimeout(() => {
                st.reconnectTimer = 0;
                this.#connect();
            }, st.retryMs);
        }
    }

    for (const [k, v] of [['CONNECTING', 0], ['OPEN', 1], ['CLOSED', 2]]) {
        Object.defineProperty(EventSource, k, { value: v, enumerable: true });
        Object.defineProperty(EventSource.prototype, k, { value: v, enumerable: true });
    }
    addHandlerProp(EventSource.prototype, 'open');
    addHandlerProp(EventSource.prototype, 'message');
    addHandlerProp(EventSource.prototype, 'error');
    Object.defineProperty(EventSource.prototype, Symbol.toStringTag, { value: 'EventSource', configurable: true });

    Object.defineProperty(globalThis, 'CloseEvent', { value: CloseEvent, writable: true, configurable: true });
    Object.defineProperty(globalThis, 'WebSocket', { value: WebSocket, writable: true, configurable: true });
    Object.defineProperty(globalThis, 'EventSource', { value: EventSource, writable: true, configurable: true });
})
)JS";

constexpr const char* kWsOpNames[] = {
    "resolveUrl",
    "open",
    "sendText",
    "sendBinary",
    "close",
    "bufferedAmount",
};

}

bool installRealtimeApis(JSContext* context, RealtimeHost* host, JSValueConst eventStreamFetch)
{
    if (!context)
        return false;

    if (host) {
        pthread_mutex_lock(&g_rtMutex);
        usize slot = kMaxRealtimeContexts;
        for (usize i = 0; i < kMaxRealtimeContexts; ++i) {
            if (g_registries[i] && g_registries[i]->context == context) {
                g_registries[i]->host = host;
                slot = i;
                break;
            }
            if (!g_registries[i] && slot == kMaxRealtimeContexts)
                slot = i;
        }
        if (slot < kMaxRealtimeContexts && !g_registries[slot]) {
            auto* reg = constructAt<RealtimeRegistry>(memory::allocate(Pool::Script, sizeof(RealtimeRegistry)));
            reg->context = context;
            reg->host = host;
            g_registries[slot] = reg;
        }
        pthread_mutex_unlock(&g_rtMutex);
    }

    JSValue nativeObj = JS_NewObject(context);
    for (int i = 0; i < static_cast<int>(sizeof(kWsOpNames) / sizeof(kWsOpNames[0])); ++i) {
        JS_SetPropertyStr(
            context,
            nativeObj,
            kWsOpNames[i],
            JS_NewCFunctionMagic(context, &wsNativeCall, kWsOpNames[i], 0, JS_CFUNC_generic_magic, i));
    }

    JSValue initFn = JS_Eval(context, kRealtimeJs, sizeof(kRealtimeJs) - 1, "<realtime-apis>", JS_EVAL_TYPE_GLOBAL | JS_EVAL_FLAG_NATIVE_CODE);
    if (JS_IsException(initFn)) {
        JS_FreeValue(context, nativeObj);
        JS_FreeValue(context, JS_GetException(context));
        return false;
    }

    JSValueConst arguments[] { nativeObj, eventStreamFetch };
    JSValue res = JS_Call(context, initFn, JS_UNDEFINED, 2, arguments);
    JS_FreeValue(context, initFn);
    JS_FreeValue(context, nativeObj);
    if (JS_IsException(res)) {
        JS_FreeValue(context, JS_GetException(context));
        return false;
    }
    JS_FreeValue(context, res);
    return true;
}

void cleanupRealtimeApis(JSContext* context)
{
    if (!context)
        return;

    RealtimeRegistry* victim = nullptr;
    pthread_mutex_lock(&g_rtMutex);
    for (usize i = 0; i < kMaxRealtimeContexts; ++i) {
        if (g_registries[i] && g_registries[i]->context == context) {
            victim = g_registries[i];
            g_registries[i] = nullptr;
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
