#pragma once

#include "base/string_view.h"
#include "base/vector.h"
#include "platform/socket.h"

struct mbedtls_ssl_config;

namespace mh::net {

enum class TlsStatus : u8 {
    Done,
    WantRead,
    WantWrite,
    Closed,
    Failed,
};

enum class TlsFailure : u8 {
    Handshake,
    OutOfMemory,
    CertificateExpired,
    CertificateNotYetValid,
    CertificateHostnameMismatch,
    CertificateUntrusted,
    CertificateInvalid,
};

struct TlsIo {
    TlsStatus status;
    usize bytes;
};

class TlsClientConfig {
public:
    TlsClientConfig();
    ~TlsClientConfig();

    TlsClientConfig(const TlsClientConfig&) = delete;
    TlsClientConfig& operator=(const TlsClientConfig&) = delete;

    bool initialize(const char* const* applicationProtocols);
    bool addTrustedCertificate(const u8* der, usize length);

    void storeSession(StringView key, const u8* data, usize length);
    bool takeSession(StringView key, Vector<u8, Pool::Network>& data);
    usize cachedSessionCount() const;
    void clearSessions();

    static constexpr usize kMaximumCachedSessions = 32;
    static constexpr usize kMaximumSessionSize = 8 * 1024;

    struct State;
    State* state() { return m_state; }

private:
    bool configure(mbedtls_ssl_config* config, const char** protocols);

    State* m_state { nullptr };
};

class TlsConnection {
public:
    explicit TlsConnection(TlsClientConfig& config);
    ~TlsConnection();

    TlsConnection(const TlsConnection&) = delete;
    TlsConnection& operator=(const TlsConnection&) = delete;

    bool begin(platform::TcpSocket& socket, StringView hostname, StringView sessionKey = StringView(), bool allowHttp2 = true);
    void reset();
    void saveSession(StringView sessionKey);
    bool offeredResumption() const { return m_offeredResumption; }
    TlsStatus handshake();
    TlsIo read(void* buffer, usize capacity);
    TlsIo write(const void* data, usize length);
    TlsStatus closeNotify();

    bool isHandshakeComplete() const;
    usize bufferedBytes() const;
    StringView applicationProtocol() const;
    StringView protocolVersion() const;
    StringView cipherSuite() const;
    int lastError() const { return m_lastError; }
    u32 verificationFlags() const;
    TlsFailure failure() const;

private:
    struct State;

    TlsClientConfig& m_config;
    State* m_state { nullptr };
    int m_lastError { 0 };
    bool m_offeredResumption { false };
    Vector<char, Pool::Network> m_sessionKey;
};

bool initializeTls();
void shutdownTls();

}
