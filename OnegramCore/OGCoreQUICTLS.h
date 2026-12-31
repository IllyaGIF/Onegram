#ifndef OG_CORE_QUIC_TLS_H
#define OG_CORE_QUIC_TLS_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
    OGQUICLevelInitial = 0,
    OGQUICLevelHandshake = 1,
    OGQUICLevelApplication = 2,
    OGQUICLevelCount = 3
};

enum {
    OGQUICCipherAES128GCM = 0x1301,
    OGQUICCipherChaCha20Poly1305 = 0x1303
};

typedef struct {
    uint8_t *data;
    size_t length;
    size_t capacity;
} OGQUICBuffer;

struct evp_pkey_st;

typedef struct {
    const char *serverName;
    const char *alpn;
    int insecure;
    const uint8_t *pinnedCertificateHash;
    const uint8_t *rememberedCertificateHash;
    const char *trustedCertificates;
    const uint8_t *transportParameters;
    size_t transportParametersLength;
    struct evp_pkey_st *clientKey;
    const uint8_t *clientCertificate;
    size_t clientCertificateLength;
    const uint8_t *peerPublicKey;
    size_t peerPublicKeyLength;
    int offerSecp256r1;
    int omitServerName;
} OGQUICTLSOptions;

typedef struct OGQUICTLS OGQUICTLS;

int OGQUICBufferAppend(OGQUICBuffer *buffer, const uint8_t *bytes, size_t length);
void OGQUICBufferConsume(OGQUICBuffer *buffer, size_t length);
void OGQUICBufferFree(OGQUICBuffer *buffer);

void OGQUICHKDFExtract(const uint8_t *salt, size_t saltLength, const uint8_t *secret, size_t secretLength, uint8_t out[32]);
void OGQUICHKDFExpandLabel(const uint8_t secret[32], const char *label, const uint8_t *context, size_t contextLength, uint8_t *out, size_t length);

OGQUICTLS *OGQUICTLSCreate(const OGQUICTLSOptions *options);
void OGQUICTLSDestroy(OGQUICTLS *tls);
int OGQUICTLSStart(OGQUICTLS *tls);
int OGQUICTLSReceive(OGQUICTLS *tls, int level, const uint8_t *bytes, size_t length);
OGQUICBuffer *OGQUICTLSOutput(OGQUICTLS *tls, int level);
int OGQUICTLSSecrets(const OGQUICTLS *tls, int level, uint8_t clientSecret[32], uint8_t serverSecret[32]);
int OGQUICTLSExportKeyingMaterial(const OGQUICTLS *tls, const uint8_t *label, size_t labelLength, const uint8_t *context, size_t contextLength, uint8_t *out, size_t length);
int OGQUICTLSCipher(const OGQUICTLS *tls);
int OGQUICTLSComplete(const OGQUICTLS *tls);
const uint8_t *OGQUICTLSPeerTransportParameters(const OGQUICTLS *tls, size_t *length);
const char *OGQUICTLSError(const OGQUICTLS *tls);
int OGQUICTLSPeerCertificateHash(const OGQUICTLS *tls, uint8_t out[32]);
int OGQUICTLSCertificateChanged(const OGQUICTLS *tls);

#ifdef __cplusplus
}
#endif

#endif
