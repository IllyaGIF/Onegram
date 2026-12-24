#ifndef TGCALLS_RTP_SRTP_SESSION_H
#define TGCALLS_RTP_SRTP_SESSION_H

#include <stddef.h>
#include <stdint.h>
#include <memory>
#include <vector>

#include <openssl/aes.h>
#include <openssl/evp.h>
#include <openssl/sha.h>

namespace tgcalls {
namespace rtp {

class SrtpCryptoContext {
public:
    enum {
        kMasterKeySize = 16,
        kMasterSaltSize = 14,
        kAeadMasterSaltSize = 12,
        kAuthTagSize = 10,
        kAeadTagSize = 16,
        kRtcpIndexSize = 4,
        kMaxOverhead = kAeadTagSize + kRtcpIndexSize
    };

    struct Statistics {
        uint32_t authenticationFailures;
        uint32_t replayedPackets;
        uint32_t malformedPackets;
    };

    SrtpCryptoContext();
    ~SrtpCryptoContext();

    bool initialize(const uint8_t *masterKey, const uint8_t *masterSalt);
    bool initializeAeadAes128Gcm(const uint8_t *masterKey, const uint8_t *masterSalt);
    bool isInitialized() const { return _initialized; }

    bool protectRtp(uint8_t *packet, size_t size, size_t capacity, size_t *outSize);
    bool unprotectRtp(uint8_t *packet, size_t size, size_t *outSize);
    bool protectRtcp(uint8_t *packet, size_t size, size_t capacity, size_t *outSize);
    bool unprotectRtcp(uint8_t *packet, size_t size, size_t *outSize);

    Statistics statistics() const { return _statistics; }

private:
    struct SessionKeys {
        AES_KEY cipher;
        uint8_t salt[14];
        SHA_CTX innerHash;
        SHA_CTX outerHash;
        EVP_CIPHER_CTX *aeadEncrypt;
        EVP_CIPHER_CTX *aeadDecrypt;
    };

    struct StreamState {
        uint32_t ssrc;
        uint32_t lastUse;
        bool rtpInitialized;
        uint32_t roc;
        uint16_t highestSequence;
        uint64_t rtpReplayWindow;
        bool rtcpInitialized;
        uint32_t rtcpOutgoingIndex;
        uint32_t rtcpHighestIndex;
        uint64_t rtcpReplayWindow;
    };

    SrtpCryptoContext(const SrtpCryptoContext &);
    SrtpCryptoContext &operator=(const SrtpCryptoContext &);

    static bool deriveKeys(const uint8_t *masterKey, const uint8_t *masterSalt, uint8_t cipherLabel, SessionKeys *keys);
    static bool deriveAeadKeys(const uint8_t *masterKey, const uint8_t *masterSalt, uint8_t cipherLabel, SessionKeys *keys);
    static void releaseKeys(SessionKeys *keys);
    static bool aeadSeal(SessionKeys &keys, const uint8_t *iv, const uint8_t *aad, size_t aadSize, const uint8_t *aadSuffix, size_t aadSuffixSize, uint8_t *data, size_t size, uint8_t *tag);
    static bool aeadOpen(SessionKeys &keys, const uint8_t *iv, const uint8_t *aad, size_t aadSize, const uint8_t *aadSuffix, size_t aadSuffixSize, uint8_t *data, size_t size, const uint8_t *tag);
    void makeAeadRtpIv(uint32_t ssrc, uint32_t roc, uint16_t sequence, uint8_t *iv) const;
    void makeAeadRtcpIv(uint32_t ssrc, uint32_t index, uint8_t *iv) const;
    bool protectRtpAead(uint8_t *packet, size_t size, size_t capacity, size_t *outSize);
    bool unprotectRtpAead(uint8_t *packet, size_t size, size_t *outSize);
    bool protectRtcpAead(uint8_t *packet, size_t size, size_t capacity, size_t *outSize);
    bool unprotectRtcpAead(uint8_t *packet, size_t size, size_t *outSize);
    static void crypt(const SessionKeys &keys, uint32_t ssrc, uint64_t index, uint8_t *data, size_t size);
    static void authenticate(const SessionKeys &keys, const uint8_t *data, size_t size, const uint8_t *suffix, size_t suffixSize, uint8_t *tag);

    StreamState *stream(uint32_t ssrc);

    bool _initialized;
    bool _aead;
    SessionKeys _rtpKeys;
    SessionKeys _rtcpKeys;
    std::vector<StreamState> _streams;
    uint32_t _useCounter;
    Statistics _statistics;
};

class SrtpSession {
public:
    static std::shared_ptr<SrtpSession> createFromDtlsKeyingMaterial(const std::vector<uint8_t> &material, bool isClient);
    static std::shared_ptr<SrtpSession> createFromDtlsKeyingMaterial(const std::vector<uint8_t> &material, bool isClient, bool aeadAes128Gcm);

    SrtpCryptoContext &outbound() { return _outbound; }
    SrtpCryptoContext &inbound() { return _inbound; }

private:
    SrtpSession() {}

    SrtpCryptoContext _outbound;
    SrtpCryptoContext _inbound;
};

}
}

#endif
