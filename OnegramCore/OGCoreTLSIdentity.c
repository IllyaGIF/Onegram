#include "OGCoreTLSIdentity.h"

#include <openssl/bio.h>
#include <openssl/crypto.h>
#include <openssl/err.h>
#include <openssl/evp.h>
#include <openssl/pem.h>
#include <openssl/rand.h>
#include <openssl/rsa.h>
#include <openssl/x509.h>
#include <stdlib.h>
#include <string.h>

static uint8_t *OGCoreTLSIdentityCopy(const unsigned char *bytes, int length, size_t *outLength)
{
    uint8_t *copy;
    if (length <= 0) return NULL;
    copy = malloc((size_t)length);
    if (!copy) return NULL;
    memcpy(copy, bytes, (size_t)length);
    *outLength = (size_t)length;
    return copy;
}

EVP_PKEY *OGCoreTLSIdentityGenerateKey(void)
{
    EVP_PKEY *key = EVP_PKEY_Q_keygen(NULL, NULL, "EC", "P-256");
    ERR_clear_error();
    return key;
}

EVP_PKEY *OGCoreTLSIdentityLoadKey(const uint8_t *der, size_t length)
{
    const unsigned char *cursor = der;
    EVP_PKEY *key;
    if (!der || !length) return NULL;
    key = d2i_AutoPrivateKey(NULL, &cursor, (long)length);
    ERR_clear_error();
    return key;
}

void OGCoreTLSIdentityRetainKey(EVP_PKEY *key)
{
    if (key) EVP_PKEY_up_ref(key);
}

void OGCoreTLSIdentityReleaseKey(EVP_PKEY *key)
{
    EVP_PKEY_free(key);
}

uint8_t *OGCoreTLSIdentityExportKey(EVP_PKEY *key, size_t *length)
{
    unsigned char *encoded = NULL;
    int size = key ? i2d_PrivateKey(key, &encoded) : -1;
    uint8_t *copy = OGCoreTLSIdentityCopy(encoded, size, length);
    if (encoded) OPENSSL_clear_free(encoded, size > 0 ? (size_t)size : 0);
    ERR_clear_error();
    return copy;
}

uint8_t *OGCoreTLSIdentityExportPublicKey(EVP_PKEY *key, size_t *length)
{
    unsigned char *encoded = NULL;
    int size = key ? i2d_PUBKEY(key, &encoded) : -1;
    uint8_t *copy = OGCoreTLSIdentityCopy(encoded, size, length);
    OPENSSL_free(encoded);
    ERR_clear_error();
    return copy;
}

uint8_t *OGCoreTLSIdentityDecodePublicKey(const char *pem, size_t *length)
{
    BIO *source;
    EVP_PKEY *key = NULL;
    uint8_t *encoded = NULL;
    if (!pem || !pem[0]) return NULL;
    source = BIO_new_mem_buf((void *)pem, -1);
    if (source) key = PEM_read_bio_PUBKEY(source, NULL, NULL, NULL);
    if (key) encoded = OGCoreTLSIdentityExportPublicKey(key, length);
    EVP_PKEY_free(key);
    BIO_free(source);
    ERR_clear_error();
    return encoded;
}

static const EVP_MD *OGCoreTLSIdentityCertificateDigest(EVP_PKEY *key)
{
    return EVP_PKEY_get_base_id(key) == EVP_PKEY_ED25519 ? NULL : EVP_sha256();
}

uint8_t *OGCoreTLSIdentityCreateCertificate(EVP_PKEY *key, long lifetimeSeconds, size_t *length)
{
    X509 *certificate = X509_new();
    X509_NAME *name = X509_NAME_new();
    unsigned char *encoded = NULL;
    uint8_t *copy = NULL;
    uint32_t serial = 0;
    int size = -1;
    if (key && certificate && name && RAND_bytes((unsigned char *)&serial, sizeof(serial)) == 1 &&
        X509_set_version(certificate, 2) == 1 &&
        ASN1_INTEGER_set(X509_get_serialNumber(certificate), (long)(serial % 0x7fffffff) + 1) == 1 &&
        X509_gmtime_adj(X509_getm_notBefore(certificate), 0) &&
        X509_gmtime_adj(X509_getm_notAfter(certificate), lifetimeSeconds) &&
        X509_set_subject_name(certificate, name) == 1 &&
        X509_set_issuer_name(certificate, name) == 1 &&
        X509_set_pubkey(certificate, key) == 1 &&
        X509_sign(certificate, key, OGCoreTLSIdentityCertificateDigest(key)) > 0)
        size = i2d_X509(certificate, &encoded);
    copy = OGCoreTLSIdentityCopy(encoded, size, length);
    OPENSSL_free(encoded);
    X509_NAME_free(name);
    X509_free(certificate);
    ERR_clear_error();
    return copy;
}

uint16_t OGCoreTLSIdentityScheme(EVP_PKEY *key)
{
    if (!key) return 0;
    switch (EVP_PKEY_get_base_id(key)) {
        case EVP_PKEY_EC:
            switch (EVP_PKEY_get_bits(key)) {
                case 256: return 0x0403;
                case 384: return 0x0503;
                case 521: return 0x0603;
                default: return 0;
            }
        case EVP_PKEY_ED25519:
            return 0x0807;
        case EVP_PKEY_RSA:
            return 0x0804;
        default:
            return 0;
    }
}

int OGCoreTLSIdentityAccepted(const uint8_t *extensions, size_t length, uint16_t scheme)
{
    size_t offset = 2, end;
    if (length < 2) return 0;
    end = 2 + (size_t)((extensions[0] << 8) | extensions[1]);
    if (end > length) return 0;
    while (offset + 4 <= end) {
        uint16_t type = (uint16_t)((extensions[offset] << 8) | extensions[offset + 1]);
        size_t size = (size_t)((extensions[offset + 2] << 8) | extensions[offset + 3]);
        const uint8_t *data = extensions + offset + 4;
        if (offset + 4 + size > end) return 0;
        if (type == 13) {
            size_t listLength;
            if (size < 2) return 0;
            listLength = (size_t)((data[0] << 8) | data[1]);
            if (listLength + 2 > size || listLength % 2) return 0;
            for (size_t i = 0; i < listLength; i += 2) {
                if ((uint16_t)((data[2 + i] << 8) | data[3 + i]) == scheme) return 1;
            }
            return 0;
        }
        offset += 4 + size;
    }
    return 1;
}

int OGCoreTLSIdentitySign(EVP_PKEY *key, uint16_t scheme, const uint8_t *transcriptHash, size_t hashLength,
                          uint8_t *signature, size_t capacity, size_t *signatureLength)
{
    static const char context[] = "TLS 1.3, client CertificateVerify";
    uint8_t content[64 + sizeof(context) + 64];
    const EVP_MD *digest = NULL;
    EVP_MD_CTX *signing;
    EVP_PKEY_CTX *parameters = NULL;
    size_t produced = capacity;
    int signedContent;
    if (!key || hashLength > 64 || scheme != OGCoreTLSIdentityScheme(key)) return 0;
    switch (scheme) {
        case 0x0403: case 0x0804: digest = EVP_sha256(); break;
        case 0x0503: digest = EVP_sha384(); break;
        case 0x0603: digest = EVP_sha512(); break;
        case 0x0807: digest = NULL; break;
        default: return 0;
    }
    memset(content, 0x20, 64);
    memcpy(content + 64, context, sizeof(context));
    memcpy(content + 64 + sizeof(context), transcriptHash, hashLength);
    signing = EVP_MD_CTX_new();
    signedContent = signing && EVP_DigestSignInit(signing, &parameters, digest, NULL, key) == 1;
    if (signedContent && scheme == 0x0804)
        signedContent = EVP_PKEY_CTX_set_rsa_padding(parameters, RSA_PKCS1_PSS_PADDING) == 1 &&
            EVP_PKEY_CTX_set_rsa_pss_saltlen(parameters, RSA_PSS_SALTLEN_DIGEST) == 1 &&
            EVP_PKEY_CTX_set_rsa_mgf1_md(parameters, digest) == 1;
    signedContent = signedContent && EVP_DigestSign(signing, signature, &produced, content, 64 + sizeof(context) + hashLength) == 1;
    EVP_MD_CTX_free(signing);
    ERR_clear_error();
    if (!signedContent) return 0;
    *signatureLength = produced;
    return 1;
}

int OGCoreTLSIdentityMatches(EVP_PKEY *peerKey, const uint8_t *publicKey, size_t length)
{
    unsigned char *encoded = NULL;
    int size = peerKey ? i2d_PUBKEY(peerKey, &encoded) : -1;
    int matches = size > 0 && (size_t)size == length && CRYPTO_memcmp(encoded, publicKey, length) == 0;
    OPENSSL_free(encoded);
    ERR_clear_error();
    return matches;
}
