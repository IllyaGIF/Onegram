#ifndef OG_CORE_TLS_IDENTITY_H
#define OG_CORE_TLS_IDENTITY_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

struct evp_pkey_st;

enum {
    OGCoreTLSIdentitySignatureLimit = 1024
};

struct evp_pkey_st *OGCoreTLSIdentityGenerateKey(void);
struct evp_pkey_st *OGCoreTLSIdentityLoadKey(const uint8_t *der, size_t length);
void OGCoreTLSIdentityRetainKey(struct evp_pkey_st *key);
void OGCoreTLSIdentityReleaseKey(struct evp_pkey_st *key);
uint8_t *OGCoreTLSIdentityExportKey(struct evp_pkey_st *key, size_t *length);
uint8_t *OGCoreTLSIdentityExportPublicKey(struct evp_pkey_st *key, size_t *length);
uint8_t *OGCoreTLSIdentityDecodePublicKey(const char *pem, size_t *length);
uint8_t *OGCoreTLSIdentityCreateCertificate(struct evp_pkey_st *key, long lifetimeSeconds, size_t *length);
uint16_t OGCoreTLSIdentityScheme(struct evp_pkey_st *key);
int OGCoreTLSIdentityAccepted(const uint8_t *extensions, size_t length, uint16_t scheme);
int OGCoreTLSIdentitySign(struct evp_pkey_st *key, uint16_t scheme, const uint8_t *transcriptHash, size_t hashLength,
                          uint8_t *signature, size_t capacity, size_t *signatureLength);
int OGCoreTLSIdentityMatches(struct evp_pkey_st *peerKey, const uint8_t *publicKey, size_t length);

#ifdef __cplusplus
}
#endif

#endif
