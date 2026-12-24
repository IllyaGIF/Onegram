#include "net/tls.h"

#include "base/hash.h"
#include "base/memory.h"
#include "base/utility.h"
#include "net/root_store.h"
#include "platform/clock.h"
#include "platform/thread.h"

#include <mbedtls/net_sockets.h>
#include <mbedtls/platform.h>
#include <mbedtls/platform_time.h>
#include <mbedtls/ssl.h>
#include <mbedtls/x509_crt.h>
#include <psa/crypto.h>

extern "C" {
#include <mbedtls/psa_util.h>
}

#include <string.h>

extern "C" mbedtls_ms_time_t mbedtls_ms_time(void)
{
    return static_cast<mbedtls_ms_time_t>(mh::platform::monotonicMilliseconds());
}

namespace mh::net {

struct CachedSession {
    Vector<char, Pool::Network> key;
    Vector<u8, Pool::Network> data;
    u64 storedAt;
};

struct TlsClientConfig::State {
    mbedtls_ssl_config config;
    mbedtls_ssl_config http1Config;
    mbedtls_x509_crt extraRoots;
    bool hasExtraRoots;
    bool hasHttp1Config;
    bool ready;
    const char* protocols[4];
    const char* http1Protocols[4];
    Vector<CachedSession, Pool::Network> sessions;
    platform::Mutex sessionMutex;
};

struct TlsConnection::State {
    mbedtls_ssl_context ssl;
    bool handshakeComplete;
};

namespace {

constexpr usize kMaximumProtocols = 3;
constexpr usize kMaximumHostnameLength = 253;

void* tlsCalloc(size_t count, size_t size)
{
    return memory::tryAllocateSizedZeroed(Pool::Network, count, size);
}

void tlsFree(void* pointer)
{
    memory::deallocateSized(Pool::Network, pointer);
}

const int kCipherSuites[] = {
    MBEDTLS_TLS1_3_CHACHA20_POLY1305_SHA256,
    MBEDTLS_TLS1_3_AES_128_GCM_SHA256,
    MBEDTLS_TLS1_3_AES_256_GCM_SHA384,
    MBEDTLS_TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256,
    MBEDTLS_TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256,
    MBEDTLS_TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256,
    MBEDTLS_TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,
    MBEDTLS_TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384,
    MBEDTLS_TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384,
    0,
};

const u16 kGroups[] = {
    MBEDTLS_SSL_IANA_TLS_GROUP_X25519,
    MBEDTLS_SSL_IANA_TLS_GROUP_SECP256R1,
    MBEDTLS_SSL_IANA_TLS_GROUP_SECP384R1,
    MBEDTLS_SSL_IANA_TLS_GROUP_NONE,
};

const u16 kSignatureAlgorithms[] = {
    MBEDTLS_TLS1_3_SIG_ECDSA_SECP256R1_SHA256,
    MBEDTLS_TLS1_3_SIG_ECDSA_SECP384R1_SHA384,
    MBEDTLS_TLS1_3_SIG_ECDSA_SECP521R1_SHA512,
    MBEDTLS_TLS1_3_SIG_RSA_PSS_RSAE_SHA256,
    MBEDTLS_TLS1_3_SIG_RSA_PSS_RSAE_SHA384,
    MBEDTLS_TLS1_3_SIG_RSA_PSS_RSAE_SHA512,
    MBEDTLS_TLS1_3_SIG_RSA_PKCS1_SHA256,
    MBEDTLS_TLS1_3_SIG_RSA_PKCS1_SHA384,
    MBEDTLS_TLS1_3_SIG_RSA_PKCS1_SHA512,
    MBEDTLS_TLS1_3_SIG_NONE,
};

bool g_libraryReady = false;

int appendCandidate(mbedtls_x509_crt*& list, const u8* der, usize length, bool copy)
{
    if (!list) {
        list = static_cast<mbedtls_x509_crt*>(mbedtls_calloc(1, sizeof(mbedtls_x509_crt)));
        if (!list)
            return MBEDTLS_ERR_X509_ALLOC_FAILED;
        mbedtls_x509_crt_init(list);
    }
    return copy ? mbedtls_x509_crt_parse_der(list, der, length) : mbedtls_x509_crt_parse_der_nocopy(list, der, length);
}

void releaseCandidates(mbedtls_x509_crt* list)
{
    if (!list)
        return;
    mbedtls_x509_crt_free(list);
    mbedtls_free(list);
}

int trustedCertificateLookup(void* context, const mbedtls_x509_crt* child, mbedtls_x509_crt** candidates)
{
    TlsClientConfig::State* state = static_cast<TlsClientConfig::State*>(context);
    *candidates = nullptr;
    mbedtls_x509_crt* list = nullptr;
    const u8* issuer = child->issuer_raw.p;
    usize issuerLength = child->issuer_raw.len;

    RootRange range = rootsWithSubjectHash(hashBytes(issuer, issuerLength));
    for (usize index = range.begin; index < range.end; ++index) {
        const RootCertificate& root = kRootCertificates[index];
        const u8* der = kRootCertificateData + root.offset;
        if (root.subjectLength != issuerLength || memcmp(der + root.subjectOffset, issuer, issuerLength) != 0)
            continue;
        int status = appendCandidate(list, der, root.length, false);
        if (status != 0) {
            releaseCandidates(list);
            return status;
        }
    }

    if (state->hasExtraRoots) {
        for (const mbedtls_x509_crt* extra = &state->extraRoots; extra && extra->raw.p; extra = extra->next) {
            if (extra->subject_raw.len != issuerLength || memcmp(extra->subject_raw.p, issuer, issuerLength) != 0)
                continue;
            int status = appendCandidate(list, extra->raw.p, extra->raw.len, true);
            if (status != 0) {
                releaseCandidates(list);
                return status;
            }
        }
    }

    *candidates = list;
    return 0;
}

int sendToSocket(void* context, const unsigned char* data, size_t length)
{
    platform::IoResult result = static_cast<platform::TcpSocket*>(context)->write(data, length);
    switch (result.status) {
    case platform::IoStatus::Done:
        return static_cast<int>(result.bytes);
    case platform::IoStatus::WouldBlock:
        return MBEDTLS_ERR_SSL_WANT_WRITE;
    case platform::IoStatus::Closed:
        return MBEDTLS_ERR_NET_CONN_RESET;
    case platform::IoStatus::Failed:
        break;
    }
    return MBEDTLS_ERR_NET_SEND_FAILED;
}

int receiveFromSocket(void* context, unsigned char* buffer, size_t capacity)
{
    platform::IoResult result = static_cast<platform::TcpSocket*>(context)->read(buffer, capacity);
    switch (result.status) {
    case platform::IoStatus::Done:
        return static_cast<int>(result.bytes);
    case platform::IoStatus::WouldBlock:
        return MBEDTLS_ERR_SSL_WANT_READ;
    case platform::IoStatus::Closed:
        return 0;
    case platform::IoStatus::Failed:
        break;
    }
    return MBEDTLS_ERR_NET_RECV_FAILED;
}

StringView fromCString(const char* string)
{
    return StringView::fromCString(string);
}

}

bool initializeTls()
{
    if (g_libraryReady)
        return true;
    mbedtls_platform_set_calloc_free(&tlsCalloc, &tlsFree);
    if (psa_crypto_init() != PSA_SUCCESS)
        return false;
    g_libraryReady = true;
    return true;
}

void shutdownTls()
{
    if (!g_libraryReady)
        return;
    mbedtls_psa_crypto_free();
    g_libraryReady = false;
}

TlsClientConfig::TlsClientConfig() = default;

TlsClientConfig::~TlsClientConfig()
{
    if (!m_state)
        return;
    mbedtls_ssl_config_free(&m_state->config);
    mbedtls_ssl_config_free(&m_state->http1Config);
    mbedtls_x509_crt_free(&m_state->extraRoots);
    destroyAt(m_state);
    memory::deallocate(Pool::Network, m_state, sizeof(State));
}

void TlsClientConfig::storeSession(StringView key, const u8* data, usize length)
{
    if (!m_state || key.isEmpty() || !length || length > kMaximumSessionSize)
        return;
    platform::MutexLocker locker(m_state->sessionMutex);
    Vector<CachedSession, Pool::Network>& sessions = m_state->sessions;
    for (usize index = 0; index < sessions.size(); ++index) {
        if (StringView(sessions[index].key.data(), sessions[index].key.size()) == key) {
            sessions.remove(index);
            break;
        }
    }
    if (sessions.size() >= kMaximumCachedSessions)
        sessions.remove(0);
    CachedSession entry { {}, {}, platform::monotonicMilliseconds() };
    entry.key.append(key.data(), key.length());
    entry.data.append(data, length);
    sessions.push(move(entry));
}

bool TlsClientConfig::takeSession(StringView key, Vector<u8, Pool::Network>& data)
{
    if (!m_state)
        return false;
    platform::MutexLocker locker(m_state->sessionMutex);
    Vector<CachedSession, Pool::Network>& sessions = m_state->sessions;
    for (usize index = 0; index < sessions.size(); ++index) {
        if (StringView(sessions[index].key.data(), sessions[index].key.size()) == key) {
            data = move(sessions[index].data);
            sessions.remove(index);
            return true;
        }
    }
    return false;
}

usize TlsClientConfig::cachedSessionCount() const
{
    if (!m_state)
        return 0;
    platform::MutexLocker locker(m_state->sessionMutex);
    return m_state->sessions.size();
}

void TlsClientConfig::clearSessions()
{
    if (!m_state)
        return;
    platform::MutexLocker locker(m_state->sessionMutex);
    m_state->sessions.clear();
}

bool TlsClientConfig::configure(mbedtls_ssl_config* config, const char** protocols)
{
    if (mbedtls_ssl_config_defaults(config, MBEDTLS_SSL_IS_CLIENT, MBEDTLS_SSL_TRANSPORT_STREAM, MBEDTLS_SSL_PRESET_DEFAULT) != 0)
        return false;
    mbedtls_ssl_conf_authmode(config, MBEDTLS_SSL_VERIFY_REQUIRED);
    mbedtls_ssl_conf_rng(config, mbedtls_psa_get_random, MBEDTLS_PSA_RANDOM_STATE);
    mbedtls_ssl_conf_ca_cb(config, &trustedCertificateLookup, m_state);
    mbedtls_ssl_conf_ciphersuites(config, kCipherSuites);
    mbedtls_ssl_conf_groups(config, kGroups);
    mbedtls_ssl_conf_sig_algs(config, kSignatureAlgorithms);
    mbedtls_ssl_conf_cert_profile(config, &mbedtls_x509_crt_profile_default);
    mbedtls_ssl_conf_min_tls_version(config, MBEDTLS_SSL_VERSION_TLS1_2);
    mbedtls_ssl_conf_max_tls_version(config, MBEDTLS_SSL_VERSION_TLS1_3);
    mbedtls_ssl_conf_session_tickets(config, MBEDTLS_SSL_SESSION_TICKETS_ENABLED);
    mbedtls_ssl_conf_tls13_enable_signal_new_session_tickets(config, MBEDTLS_SSL_TLS1_3_SIGNAL_NEW_SESSION_TICKETS_ENABLED);
    return !protocols[0] || mbedtls_ssl_conf_alpn_protocols(config, protocols) == 0;
}

bool TlsClientConfig::initialize(const char* const* applicationProtocols)
{
    MH_CHECK(!m_state);
    if (!initializeTls())
        return false;
    void* storage = memory::tryAllocate(Pool::Network, sizeof(State));
    if (!storage)
        return false;
    m_state = constructAt<State>(storage);
    mbedtls_ssl_config_init(&m_state->config);
    mbedtls_ssl_config_init(&m_state->http1Config);
    mbedtls_x509_crt_init(&m_state->extraRoots);

    usize count = 0;
    usize http1Count = 0;
    bool offersHttp2 = false;
    if (applicationProtocols) {
        while (applicationProtocols[count]) {
            MH_CHECK(count < kMaximumProtocols);
            const char* protocol = applicationProtocols[count];
            m_state->protocols[count++] = protocol;
            if (strcmp(protocol, "h2") == 0)
                offersHttp2 = true;
            else
                m_state->http1Protocols[http1Count++] = protocol;
        }
    }
    m_state->protocols[count] = nullptr;
    m_state->http1Protocols[http1Count] = nullptr;
    if (!configure(&m_state->config, m_state->protocols))
        return false;
    if (offersHttp2) {
        if (!configure(&m_state->http1Config, m_state->http1Protocols))
            return false;
        m_state->hasHttp1Config = true;
    }
    m_state->ready = true;
    return true;
}

bool TlsClientConfig::addTrustedCertificate(const u8* der, usize length)
{
    MH_CHECK(m_state);
    if (mbedtls_x509_crt_parse_der(&m_state->extraRoots, der, length) != 0)
        return false;
    m_state->hasExtraRoots = true;
    return true;
}

TlsConnection::TlsConnection(TlsClientConfig& config)
    : m_config(config)
{
}

TlsConnection::~TlsConnection()
{
    reset();
}

void TlsConnection::reset()
{
    if (m_state) {
        mbedtls_ssl_free(&m_state->ssl);
        memory::deallocate(Pool::Network, m_state, sizeof(State));
        m_state = nullptr;
    }
    m_lastError = 0;
    m_offeredResumption = false;
    m_sessionKey.clear();
}

void TlsConnection::saveSession(StringView sessionKey)
{
    if (!m_state || !m_state->handshakeComplete || sessionKey.isEmpty())
        return;
    mbedtls_ssl_session session;
    mbedtls_ssl_session_init(&session);
    if (mbedtls_ssl_get_session(&m_state->ssl, &session) == 0) {
        size_t needed = 0;
        mbedtls_ssl_session_save(&session, nullptr, 0, &needed);
        if (needed && needed <= TlsClientConfig::kMaximumSessionSize) {
            Vector<u8, Pool::Network> buffer;
            u8* data = buffer.appendUninitialized(needed);
            size_t written = 0;
            if (mbedtls_ssl_session_save(&session, data, needed, &written) == 0)
                m_config.storeSession(sessionKey, data, written);
        }
    }
    mbedtls_ssl_session_free(&session);
}

bool TlsConnection::begin(platform::TcpSocket& socket, StringView hostname, StringView sessionKey, bool allowHttp2)
{
    MH_CHECK(!m_state);
    if (!m_config.state() || !m_config.state()->ready) {
        m_lastError = MBEDTLS_ERR_SSL_BAD_INPUT_DATA;
        return false;
    }
    if (hostname.isEmpty() || hostname.length() > kMaximumHostnameLength)
        return false;
    m_sessionKey.append(sessionKey.data(), sessionKey.length());
    m_state = static_cast<State*>(memory::tryAllocate(Pool::Network, sizeof(State)));
    if (!m_state) {
        m_lastError = MBEDTLS_ERR_SSL_ALLOC_FAILED;
        return false;
    }
    memset(m_state, 0, sizeof(State));
    mbedtls_ssl_init(&m_state->ssl);
    TlsClientConfig::State* shared = m_config.state();
    m_lastError = mbedtls_ssl_setup(&m_state->ssl, !allowHttp2 && shared->hasHttp1Config ? &shared->http1Config : &shared->config);
    if (m_lastError != 0)
        return false;
    char terminated[kMaximumHostnameLength + 1];
    memcpy(terminated, hostname.data(), hostname.length());
    terminated[hostname.length()] = '\0';
    m_lastError = mbedtls_ssl_set_hostname(&m_state->ssl, terminated);
    if (m_lastError != 0)
        return false;
    mbedtls_ssl_set_bio(&m_state->ssl, &socket, &sendToSocket, &receiveFromSocket, nullptr);
    Vector<u8, Pool::Network> saved;
    if (!sessionKey.isEmpty() && m_config.takeSession(sessionKey, saved)) {
        mbedtls_ssl_session session;
        mbedtls_ssl_session_init(&session);
        if (mbedtls_ssl_session_load(&session, saved.data(), saved.size()) == 0 && mbedtls_ssl_set_session(&m_state->ssl, &session) == 0)
            m_offeredResumption = true;
        mbedtls_ssl_session_free(&session);
    }
    return true;
}

TlsStatus TlsConnection::handshake()
{
    MH_CHECK(m_state);
    int status = mbedtls_ssl_handshake(&m_state->ssl);
    if (status == 0) {
        m_state->handshakeComplete = true;
        return TlsStatus::Done;
    }
    if (status == MBEDTLS_ERR_SSL_WANT_READ)
        return TlsStatus::WantRead;
    if (status == MBEDTLS_ERR_SSL_WANT_WRITE)
        return TlsStatus::WantWrite;
    m_lastError = status;
    return TlsStatus::Failed;
}

TlsIo TlsConnection::read(void* buffer, usize capacity)
{
    MH_CHECK(m_state && m_state->handshakeComplete);
    while (true) {
        int status = mbedtls_ssl_read(&m_state->ssl, static_cast<unsigned char*>(buffer), capacity);
        if (status > 0)
            return TlsIo { TlsStatus::Done, static_cast<usize>(status) };
        if (status == 0 || status == MBEDTLS_ERR_SSL_PEER_CLOSE_NOTIFY || status == MBEDTLS_ERR_SSL_CONN_EOF)
            return TlsIo { TlsStatus::Closed, 0 };
        if (status == MBEDTLS_ERR_SSL_WANT_READ)
            return TlsIo { TlsStatus::WantRead, 0 };
        if (status == MBEDTLS_ERR_SSL_WANT_WRITE)
            return TlsIo { TlsStatus::WantWrite, 0 };
        if (status == MBEDTLS_ERR_SSL_RECEIVED_NEW_SESSION_TICKET) {
            saveSession(StringView(m_sessionKey.data(), m_sessionKey.size()));
            continue;
        }
        m_lastError = status;
        return TlsIo { TlsStatus::Failed, 0 };
    }
}

TlsIo TlsConnection::write(const void* data, usize length)
{
    MH_CHECK(m_state && m_state->handshakeComplete);
    while (true) {
        int status = mbedtls_ssl_write(&m_state->ssl, static_cast<const unsigned char*>(data), length);
        if (status >= 0)
            return TlsIo { TlsStatus::Done, static_cast<usize>(status) };
        if (status == MBEDTLS_ERR_SSL_WANT_READ)
            return TlsIo { TlsStatus::WantRead, 0 };
        if (status == MBEDTLS_ERR_SSL_WANT_WRITE)
            return TlsIo { TlsStatus::WantWrite, 0 };
        if (status == MBEDTLS_ERR_SSL_RECEIVED_NEW_SESSION_TICKET) {
            saveSession(StringView(m_sessionKey.data(), m_sessionKey.size()));
            continue;
        }
        m_lastError = status;
        return TlsIo { TlsStatus::Failed, 0 };
    }
}

TlsStatus TlsConnection::closeNotify()
{
    MH_CHECK(m_state);
    int status = mbedtls_ssl_close_notify(&m_state->ssl);
    if (status == 0)
        return TlsStatus::Done;
    if (status == MBEDTLS_ERR_SSL_WANT_READ)
        return TlsStatus::WantRead;
    if (status == MBEDTLS_ERR_SSL_WANT_WRITE)
        return TlsStatus::WantWrite;
    m_lastError = status;
    return TlsStatus::Failed;
}

bool TlsConnection::isHandshakeComplete() const
{
    return m_state && m_state->handshakeComplete;
}

usize TlsConnection::bufferedBytes() const
{
    return m_state ? mbedtls_ssl_get_bytes_avail(&m_state->ssl) : 0;
}

StringView TlsConnection::applicationProtocol() const
{
    return m_state ? fromCString(mbedtls_ssl_get_alpn_protocol(&m_state->ssl)) : StringView();
}

StringView TlsConnection::protocolVersion() const
{
    return m_state ? fromCString(mbedtls_ssl_get_version(&m_state->ssl)) : StringView();
}

StringView TlsConnection::cipherSuite() const
{
    return m_state ? fromCString(mbedtls_ssl_get_ciphersuite(&m_state->ssl)) : StringView();
}

u32 TlsConnection::verificationFlags() const
{
    return m_state ? mbedtls_ssl_get_verify_result(&m_state->ssl) : 0;
}

TlsFailure TlsConnection::failure() const
{
    if (m_lastError == MBEDTLS_ERR_SSL_ALLOC_FAILED || m_lastError == MBEDTLS_ERR_X509_ALLOC_FAILED)
        return TlsFailure::OutOfMemory;
    u32 flags = verificationFlags();
    if (!flags || flags == 0xffffffffu)
        return TlsFailure::Handshake;
    if (flags & MBEDTLS_X509_BADCERT_EXPIRED)
        return TlsFailure::CertificateExpired;
    if (flags & MBEDTLS_X509_BADCERT_FUTURE)
        return TlsFailure::CertificateNotYetValid;
    if (flags & MBEDTLS_X509_BADCERT_CN_MISMATCH)
        return TlsFailure::CertificateHostnameMismatch;
    if (flags & MBEDTLS_X509_BADCERT_NOT_TRUSTED)
        return TlsFailure::CertificateUntrusted;
    return TlsFailure::CertificateInvalid;
}

}
