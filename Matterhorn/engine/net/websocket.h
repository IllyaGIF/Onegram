#pragma once

#include "base/compiler.h"
#include "base/string_view.h"
#include "base/vector.h"
#include "net/load_group.h"
#include "net/connect_race.h"
#include "net/event_loop.h"
#include "net/http_transaction.h"
#include "net/resolver.h"
#include "net/tls.h"
#include "net/url.h"
#include "platform/socket.h"

#include "js/js.h"

namespace mh::net {

class WebSocketDelegate {
public:
    virtual void onWebSocketOpen(StringView protocol, StringView extensions) = 0;
    virtual void onWebSocketMessage(const u8* data, usize length, bool isBinary) = 0;
    virtual void onWebSocketError() = 0;
    virtual void onWebSocketClose(u16 code, StringView reason, bool wasClean) = 0;
    virtual void onWebSocketDrained(usize) {}
    virtual void onWebSocketCookie(StringView) {}

protected:
    ~WebSocketDelegate() = default;
};

class WebSocketClient final : private IoHandler, private ConnectRaceDelegate {
public:
    WebSocketClient(NetworkContext& network, WebSocketDelegate& delegate);
    ~WebSocketClient();

    WebSocketClient(const WebSocketClient&) = delete;
    WebSocketClient& operator=(const WebSocketClient&) = delete;

    static bool supports(const Url& url);

    bool connect(const Url& url, StringView origin, StringView protocols, StringView cookies, StringView userAgent);
    bool send(const u8* data, usize length, bool isBinary);
    void close(u16 code, StringView reason);
    void abort();

    usize bufferedAmount() const { return m_userBufferedBytes; }

    static constexpr usize kMaxFramePayload = 16u << 20;

private:
    enum class Phase : u8 {
        Idle,
        Resolving,
        TcpConnecting,
        TlsHandshaking,
        HttpUpgrading,
        Open,
        Closing,
        Closed,
    };

    static void onResolved(void* self, ResolveResult& result);
    static void closeTimedOut(void* self);
    void onConnectWon(platform::TcpSocket& socket) override;
    void onConnectFailed(bool timedOut) override;
    void onIoReady(bool readable, bool writable, bool failed) override;

    void advanceTls();
    void flushWrites();
    void pumpReads();
    bool parseUpgradeResponse();
    bool processFrames();
    void dropSentBytes();
    bool enqueueFrame(u8 opcode, const u8* payload, usize length);
    void updateWatch();
    const char* phaseName() const;
    void tracePhase(const char* name, u16 code) const;
    void failConnection(u16 closeCode = 1006);
    void finishClose(u16 code, StringView reason, bool clean);

    NetworkContext& m_network;
    WebSocketDelegate& m_delegate;
    Phase m_phase { Phase::Idle };
    bool m_secure { false };
    bool m_watching { false };
    bool m_sentClose { false };
    bool m_receivedClose { false };
    TimerId m_closeTimeout;
    u64 m_connectTime { 0 };
    u16 m_upgradeStatus { 0 };
    u16 m_peerCloseCode { 1005 };
    Vector<char, Pool::Network> m_peerCloseReason;

    Resolver::Request* m_resolveReq { nullptr };
    usize m_addressCount { 0 };

    platform::TcpSocket m_socket;
    TlsConnection m_tls;
    ConnectRace m_race;

    Vector<char, Pool::Network> m_hostname;
    Vector<char, Pool::Network> m_hostHeader;
    Vector<char, Pool::Network> m_pathAndQuery;
    Vector<char, Pool::Network> m_origin;
    Vector<char, Pool::Network> m_protocols;
    char m_expectedAccept[32] {};

    struct PayloadSpan {
        u32 begin;
        u32 end;
    };
    Vector<u8, Pool::Network> m_writeBuf;
    Vector<PayloadSpan, Pool::Network> m_payloadSpans;
    usize m_nextPayloadSpan { 0 };
    usize m_writeOffset { 0 };
    usize m_userBufferedBytes { 0 };

    Vector<u8, Pool::Network> m_readBuf;
    Vector<u8, Pool::Network> m_fragmentBuf;
    u8 m_fragmentOpcode { 0 };
    bool m_inFragment { false };
};

class RealtimeHost {
public:
    virtual NetworkContext& realtimeNetwork() = 0;
    virtual LoadGroup* realtimeLoadGroup() = 0;
    virtual const Url& realtimeBaseUrl() const = 0;
    virtual const Url& realtimeOriginUrl() const = 0;
    virtual const Url& realtimeTopOrigin() const = 0;
    virtual bool realtimeOpaqueOrigin() const = 0;
    virtual bool realtimeCrossSiteCookies() const = 0;
    virtual bool realtimeUpgradesInsecure() const = 0;
    virtual void realtimeAfterCallback() = 0;

protected:
    ~RealtimeHost() = default;
};

bool installRealtimeApis(js::Context* context, RealtimeHost* host, js::Value eventStreamFetch);
void cleanupRealtimeApis(js::Context* context);

}
