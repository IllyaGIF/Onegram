#include "OGCoreTLS.h"
#include "OGCoreBrotli.h"
#include "OGCoreSocket.h"
#include "OGCoreStream.h"
#include "OGCoreTLSIdentity.h"
#include "VLESSMLKEM.h"
#include "monocypher.h"
#include <errno.h>
#include <openssl/bio.h>
#include <openssl/crypto.h>
#include <openssl/err.h>
#include <openssl/evp.h>
#include <openssl/hmac.h>
#include <openssl/pem.h>
#include <openssl/rand.h>
#include <openssl/rsa.h>
#include <openssl/x509.h>
#include <openssl/x509v3.h>
#include <poll.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <time.h>
#include <zlib.h>

enum {
    OGCoreTLSRecordChange = 20,
    OGCoreTLSRecordAlert = 21,
    OGCoreTLSRecordHandshake = 22,
    OGCoreTLSRecordData = 23,
    OGCoreTLSPlainLimit = 16384,
    OGCoreTLSRecordLimit = 16384 + 2048,
    OGCoreTLSInputCapacity = 2 * (OGCoreTLSRecordLimit + 5),
    OGCoreTLSHandshakeLimit = 262144,
    OGCoreTLSCertificateLimit = 16,
    OGCoreTLSHashLimit = 64,
    OGCoreTLSVersionModern = 0x0304,
    OGCoreTLSVersionClassic = 0x0303
};

enum {
    OGCoreTLSMessageHelloRequest = 0,
    OGCoreTLSMessageServerHello = 2,
    OGCoreTLSMessageTicket = 4,
    OGCoreTLSMessageExtensions = 8,
    OGCoreTLSMessageCertificate = 11,
    OGCoreTLSMessageKeyExchange = 12,
    OGCoreTLSMessageCertificateRequest = 13,
    OGCoreTLSMessageHelloDone = 14,
    OGCoreTLSMessageCertificateVerify = 15,
    OGCoreTLSMessageClientKeyExchange = 16,
    OGCoreTLSMessageFinished = 20,
    OGCoreTLSMessageStatus = 22,
    OGCoreTLSMessageKeyUpdate = 24,
    OGCoreTLSMessageCompressedCertificate = 25
};

typedef enum {
    OGCoreTLSProtectionNone = 0,
    OGCoreTLSProtectionModern,
    OGCoreTLSProtectionCounter,
    OGCoreTLSProtectionStream,
    OGCoreTLSProtectionBlock
} OGCoreTLSProtection;

typedef enum {
    OGCoreTLSAlgorithmGCM = 1,
    OGCoreTLSAlgorithmChaCha,
    OGCoreTLSAlgorithmCBC
} OGCoreTLSAlgorithm;

typedef struct {
    uint16_t identifier;
    uint8_t modern;
    uint8_t staticExchange;
    uint8_t algorithm;
    uint8_t keyLength;
    uint8_t wideHash;
    uint8_t macLength;
    const char *name;
} OGCoreTLSSuite;

static const OGCoreTLSSuite OGCoreTLSSuites[] = {
    {0x1301, 1, 0, OGCoreTLSAlgorithmGCM, 16, 0, 0, "TLS_AES_128_GCM_SHA256"},
    {0x1302, 1, 0, OGCoreTLSAlgorithmGCM, 32, 1, 0, "TLS_AES_256_GCM_SHA384"},
    {0x1303, 1, 0, OGCoreTLSAlgorithmChaCha, 32, 0, 0, "TLS_CHACHA20_POLY1305_SHA256"},
    {0xc02b, 0, 0, OGCoreTLSAlgorithmGCM, 16, 0, 0, "ECDHE-ECDSA-AES128-GCM-SHA256"},
    {0xc02f, 0, 0, OGCoreTLSAlgorithmGCM, 16, 0, 0, "ECDHE-RSA-AES128-GCM-SHA256"},
    {0xc02c, 0, 0, OGCoreTLSAlgorithmGCM, 32, 1, 0, "ECDHE-ECDSA-AES256-GCM-SHA384"},
    {0xc030, 0, 0, OGCoreTLSAlgorithmGCM, 32, 1, 0, "ECDHE-RSA-AES256-GCM-SHA384"},
    {0xcca9, 0, 0, OGCoreTLSAlgorithmChaCha, 32, 0, 0, "ECDHE-ECDSA-CHACHA20-POLY1305"},
    {0xcca8, 0, 0, OGCoreTLSAlgorithmChaCha, 32, 0, 0, "ECDHE-RSA-CHACHA20-POLY1305"},
    {0xc009, 0, 0, OGCoreTLSAlgorithmCBC, 16, 0, 20, "ECDHE-ECDSA-AES128-SHA"},
    {0xc00a, 0, 0, OGCoreTLSAlgorithmCBC, 32, 0, 20, "ECDHE-ECDSA-AES256-SHA"},
    {0xc013, 0, 0, OGCoreTLSAlgorithmCBC, 16, 0, 20, "ECDHE-RSA-AES128-SHA"},
    {0xc014, 0, 0, OGCoreTLSAlgorithmCBC, 32, 0, 20, "ECDHE-RSA-AES256-SHA"},
    {0xc023, 0, 0, OGCoreTLSAlgorithmCBC, 16, 0, 32, "ECDHE-ECDSA-AES128-SHA256"},
    {0xc027, 0, 0, OGCoreTLSAlgorithmCBC, 16, 0, 32, "ECDHE-RSA-AES128-SHA256"},
    {0x009c, 0, 1, OGCoreTLSAlgorithmGCM, 16, 0, 0, "AES128-GCM-SHA256"},
    {0x009d, 0, 1, OGCoreTLSAlgorithmGCM, 32, 1, 0, "AES256-GCM-SHA384"},
    {0x002f, 0, 1, OGCoreTLSAlgorithmCBC, 16, 0, 20, "AES128-SHA"},
    {0x0035, 0, 1, OGCoreTLSAlgorithmCBC, 32, 0, 20, "AES256-SHA"},
    {0x003c, 0, 1, OGCoreTLSAlgorithmCBC, 16, 0, 32, "AES128-SHA256"},
    {0x003d, 0, 1, OGCoreTLSAlgorithmCBC, 32, 0, 32, "AES256-SHA256"}
};

typedef struct {
    OGCoreTLSProtection protection;
    const OGCoreTLSSuite *suite;
    uint8_t key[32];
    uint8_t iv[12];
    uint8_t macKey[32];
    uint8_t secret[OGCoreTLSHashLimit];
    uint64_t sequence;
    EVP_CIPHER_CTX *context;
} OGCoreTLSDirection;

typedef struct {
    uint8_t *data;
    size_t length;
    size_t capacity;
    int failed;
} OGCoreTLSBuffer;

struct OGCoreTLSTrust {
    X509_STORE *store;
};

struct OGCoreTLS {
    int fd;
    uint16_t version;
    const OGCoreTLSSuite *suite;
    OGCoreTLSDirection incoming;
    OGCoreTLSDirection outgoing;
    pthread_mutex_t outgoingLock;
    uint8_t input[OGCoreTLSInputCapacity];
    size_t inputStart;
    size_t inputEnd;
    uint8_t plain[OGCoreTLSRecordLimit];
    size_t plainStart;
    size_t plainEnd;
    OGCoreTLSBuffer handshake;
    size_t handshakeStart;
    int closed;
    int failed;
    int detached;
    int alert;
    int (*cancelled)(void *);
    void *cancelContext;
    size_t (*openRecord)(void *, uint8_t *, size_t);
    void *recordContext;
    int64_t deadline;
};

typedef struct {
    OGCoreTLS *tls;
    const OGCoreTLSOptions *options;
    OGCoreTLSReport *report;
    OGCoreTLSHelloPlan plan;
    OGCoreTLSBuffer transcript;
    const char *names[OGCoreTLSHelloNameLimit];
    size_t nameCount;
    uint8_t x25519Private[32];
    uint8_t x25519Public[32];
    uint8_t *hybridPrivate;
    uint8_t *hybridPublic;
    EVP_PKEY *curveKey;
    uint16_t curveGroup;
    uint8_t curvePublic[133];
    size_t curvePublicLength;
    uint8_t authentication[32];
    int authenticated;
    uint8_t serverRandom[32];
    uint8_t shared[66];
    size_t sharedLength;
    uint8_t handshakeSecret[OGCoreTLSHashLimit];
    uint8_t master[OGCoreTLSHashLimit];
    uint8_t clientSecret[OGCoreTLSHashLimit];
    uint8_t serverSecret[OGCoreTLSHashLimit];
    X509 *leaf;
    EVP_PKEY *peerKey;
    uint16_t peerScheme;
    int extendedMaster;
    int settingsAccepted;
    int ticketExpected;
    int certificateRequested;
    int changeSent;
    uint16_t exchangeGroup;
    OGCoreTLSProtection classicProtection;
    uint8_t requestContext[255];
    size_t requestContextLength;
} OGCoreTLSHandshake;

static int64_t OGCoreTLSNow(void)
{
    struct timeval now;
    gettimeofday(&now, NULL);
    return (int64_t)now.tv_sec * 1000 + now.tv_usec / 1000;
}

static uint16_t OGCoreTLSRead16(const uint8_t *bytes)
{
    return (uint16_t)((bytes[0] << 8) | bytes[1]);
}

static uint32_t OGCoreTLSRead24(const uint8_t *bytes)
{
    return ((uint32_t)bytes[0] << 16) | ((uint32_t)bytes[1] << 8) | bytes[2];
}

static void OGCoreTLSAppend(OGCoreTLSBuffer *buffer, const void *bytes, size_t length)
{
    if (buffer->failed) return;
    if (buffer->length + length > buffer->capacity) {
        size_t capacity = buffer->capacity ? buffer->capacity : 2048;
        uint8_t *data;
        while (capacity < buffer->length + length) capacity *= 2;
        if (capacity > 4 * OGCoreTLSHandshakeLimit || !(data = realloc(buffer->data, capacity))) {
            buffer->failed = 1;
            return;
        }
        buffer->data = data;
        buffer->capacity = capacity;
    }
    if (length) memcpy(buffer->data + buffer->length, bytes, length);
    buffer->length += length;
}

static void OGCoreTLSAppend8(OGCoreTLSBuffer *buffer, uint8_t value)
{
    OGCoreTLSAppend(buffer, &value, 1);
}

static void OGCoreTLSAppend16(OGCoreTLSBuffer *buffer, uint16_t value)
{
    uint8_t bytes[2] = {(uint8_t)(value >> 8), (uint8_t)value};
    OGCoreTLSAppend(buffer, bytes, 2);
}

static void OGCoreTLSAppend24(OGCoreTLSBuffer *buffer, uint32_t value)
{
    uint8_t bytes[3] = {(uint8_t)(value >> 16), (uint8_t)(value >> 8), (uint8_t)value};
    OGCoreTLSAppend(buffer, bytes, 3);
}

static void OGCoreTLSRelease(OGCoreTLSBuffer *buffer)
{
    if (buffer->data) OPENSSL_cleanse(buffer->data, buffer->capacity);
    free(buffer->data);
    memset(buffer, 0, sizeof(*buffer));
}

static const OGCoreTLSSuite *OGCoreTLSFindSuite(uint16_t identifier)
{
    for (size_t i = 0; i < sizeof(OGCoreTLSSuites) / sizeof(OGCoreTLSSuites[0]); i++) {
        if (OGCoreTLSSuites[i].identifier == identifier) return &OGCoreTLSSuites[i];
    }
    return NULL;
}

const char *OGCoreTLSCipherName(uint16_t cipher)
{
    const OGCoreTLSSuite *suite = OGCoreTLSFindSuite(cipher);
    return suite ? suite->name : "unknown";
}

const char *OGCoreTLSVersionName(uint16_t version)
{
    return version == OGCoreTLSVersionModern ? "TLSv1.3" : version == OGCoreTLSVersionClassic ? "TLSv1.2" : "unknown";
}

static const EVP_MD *OGCoreTLSDigest(const OGCoreTLSSuite *suite)
{
    return suite->wideHash ? EVP_sha384() : EVP_sha256();
}

static size_t OGCoreTLSDigestLength(const OGCoreTLSSuite *suite)
{
    return suite->wideHash ? 48 : 32;
}

static int OGCoreTLSHash(const OGCoreTLSSuite *suite, const uint8_t *data, size_t length, uint8_t *out)
{
    unsigned produced = 0;
    return EVP_Digest(data, length, out, &produced, OGCoreTLSDigest(suite), NULL) == 1;
}

static int OGCoreTLSMAC(const EVP_MD *digest, const uint8_t *key, size_t keyLength, const uint8_t *data, size_t length, uint8_t *out)
{
    unsigned produced = 0;
    return HMAC(digest, key, (int)keyLength, data, length, out, &produced) != NULL;
}

static int OGCoreTLSExpand(const OGCoreTLSSuite *suite, const uint8_t *secret, const char *label,
                           const uint8_t *context, size_t contextLength, uint8_t *out, size_t outLength)
{
    const EVP_MD *digest = OGCoreTLSDigest(suite);
    size_t hashLength = OGCoreTLSDigestLength(suite), labelLength = strlen(label), infoLength = 0, produced = 0, previous = 0;
    uint8_t info[2 + 1 + 6 + 32 + 1 + OGCoreTLSHashLimit], block[OGCoreTLSHashLimit], input[OGCoreTLSHashLimit + sizeof(info) + 1];
    uint8_t counter = 1;
    if (labelLength > 32 || contextLength > OGCoreTLSHashLimit || outLength > 255) return 0;
    info[infoLength++] = (uint8_t)(outLength >> 8);
    info[infoLength++] = (uint8_t)outLength;
    info[infoLength++] = (uint8_t)(6 + labelLength);
    memcpy(info + infoLength, "tls13 ", 6);
    infoLength += 6;
    memcpy(info + infoLength, label, labelLength);
    infoLength += labelLength;
    info[infoLength++] = (uint8_t)contextLength;
    if (contextLength) memcpy(info + infoLength, context, contextLength);
    infoLength += contextLength;
    while (produced < outLength) {
        size_t chunk = outLength - produced < hashLength ? outLength - produced : hashLength;
        memcpy(input, block, previous);
        memcpy(input + previous, info, infoLength);
        input[previous + infoLength] = counter++;
        if (!OGCoreTLSMAC(digest, secret, hashLength, input, previous + infoLength + 1, block)) return 0;
        memcpy(out + produced, block, chunk);
        produced += chunk;
        previous = hashLength;
    }
    OPENSSL_cleanse(block, sizeof(block));
    OPENSSL_cleanse(input, sizeof(input));
    return 1;
}

static int OGCoreTLSClassicExpand(const OGCoreTLSSuite *suite, const uint8_t *secret, size_t secretLength, const char *label,
                                  const uint8_t *seed, size_t seedLength, uint8_t *out, size_t outLength)
{
    const EVP_MD *digest = OGCoreTLSDigest(suite);
    size_t hashLength = OGCoreTLSDigestLength(suite), labelLength = strlen(label), produced = 0;
    uint8_t chain[OGCoreTLSHashLimit], block[OGCoreTLSHashLimit], input[OGCoreTLSHashLimit + 32 + 160];
    if (labelLength > 32 || seedLength > 160) return 0;
    memcpy(input, label, labelLength);
    memcpy(input + labelLength, seed, seedLength);
    if (!OGCoreTLSMAC(digest, secret, secretLength, input, labelLength + seedLength, chain)) return 0;
    while (produced < outLength) {
        size_t chunk = outLength - produced < hashLength ? outLength - produced : hashLength;
        memcpy(input, chain, hashLength);
        memcpy(input + hashLength, label, labelLength);
        memcpy(input + hashLength + labelLength, seed, seedLength);
        if (!OGCoreTLSMAC(digest, secret, secretLength, input, hashLength + labelLength + seedLength, block) ||
            !OGCoreTLSMAC(digest, secret, secretLength, chain, hashLength, chain)) return 0;
        memcpy(out + produced, block, chunk);
        produced += chunk;
    }
    OPENSSL_cleanse(chain, sizeof(chain));
    OPENSSL_cleanse(block, sizeof(block));
    OPENSSL_cleanse(input, sizeof(input));
    return 1;
}

static void OGCoreTLSDirectionReset(OGCoreTLSDirection *direction)
{
    if (direction->context) EVP_CIPHER_CTX_free(direction->context);
    OPENSSL_cleanse(direction, sizeof(*direction));
}

static int OGCoreTLSDirectionArm(OGCoreTLSDirection *direction, const OGCoreTLSSuite *suite, OGCoreTLSProtection protection)
{
    if (direction->context) EVP_CIPHER_CTX_free(direction->context);
    direction->context = NULL;
    direction->suite = suite;
    direction->protection = protection;
    direction->sequence = 0;
    if (suite->algorithm == OGCoreTLSAlgorithmChaCha) return 1;
    direction->context = EVP_CIPHER_CTX_new();
    return direction->context != NULL;
}

static int OGCoreTLSDirectionModern(OGCoreTLSDirection *direction, const OGCoreTLSSuite *suite, const uint8_t *secret)
{
    memcpy(direction->secret, secret, OGCoreTLSDigestLength(suite));
    return OGCoreTLSExpand(suite, secret, "key", NULL, 0, direction->key, suite->keyLength) &&
        OGCoreTLSExpand(suite, secret, "iv", NULL, 0, direction->iv, 12) &&
        OGCoreTLSDirectionArm(direction, suite, OGCoreTLSProtectionModern);
}

static const EVP_CIPHER *OGCoreTLSBlockCipher(const OGCoreTLSSuite *suite)
{
    if (suite->algorithm == OGCoreTLSAlgorithmGCM) return suite->keyLength == 16 ? EVP_aes_128_gcm() : EVP_aes_256_gcm();
    return suite->keyLength == 16 ? EVP_aes_128_cbc() : EVP_aes_256_cbc();
}

static void OGCoreTLSNonce(const OGCoreTLSDirection *direction, uint8_t nonce[12])
{
    memcpy(nonce, direction->iv, 12);
    for (int i = 0; i < 8; i++) nonce[11 - i] ^= (uint8_t)(direction->sequence >> (8 * i));
}

static int OGCoreTLSSealAEAD(OGCoreTLSDirection *direction, const uint8_t nonce[12], const uint8_t *aad, size_t aadLength,
                             const uint8_t *plain, size_t length, uint8_t *out)
{
    int produced = 0;
    if (direction->suite->algorithm == OGCoreTLSAlgorithmChaCha) {
        crypto_aead_ctx context;
        crypto_aead_init_ietf(&context, direction->key, nonce);
        crypto_aead_write(&context, out, out + length, aad, aadLength, plain, length);
        crypto_wipe(&context, sizeof(context));
        return 1;
    }
    return EVP_EncryptInit_ex(direction->context, OGCoreTLSBlockCipher(direction->suite), NULL, NULL, NULL) == 1 &&
        EVP_CIPHER_CTX_ctrl(direction->context, EVP_CTRL_GCM_SET_IVLEN, 12, NULL) == 1 &&
        EVP_EncryptInit_ex(direction->context, NULL, NULL, direction->key, nonce) == 1 &&
        EVP_EncryptUpdate(direction->context, NULL, &produced, aad, (int)aadLength) == 1 &&
        (!length || EVP_EncryptUpdate(direction->context, out, &produced, plain, (int)length) == 1) &&
        EVP_EncryptFinal_ex(direction->context, out + length, &produced) == 1 &&
        EVP_CIPHER_CTX_ctrl(direction->context, EVP_CTRL_GCM_GET_TAG, 16, out + length) == 1;
}

static int OGCoreTLSOpenAEAD(OGCoreTLSDirection *direction, const uint8_t nonce[12], const uint8_t *aad, size_t aadLength,
                             uint8_t *sealed, size_t length)
{
    int produced = 0;
    if (direction->suite->algorithm == OGCoreTLSAlgorithmChaCha) {
        crypto_aead_ctx context;
        int result;
        crypto_aead_init_ietf(&context, direction->key, nonce);
        result = crypto_aead_read(&context, sealed, sealed + length, aad, aadLength, sealed, length);
        crypto_wipe(&context, sizeof(context));
        return result == 0;
    }
    return EVP_DecryptInit_ex(direction->context, OGCoreTLSBlockCipher(direction->suite), NULL, NULL, NULL) == 1 &&
        EVP_CIPHER_CTX_ctrl(direction->context, EVP_CTRL_GCM_SET_IVLEN, 12, NULL) == 1 &&
        EVP_DecryptInit_ex(direction->context, NULL, NULL, direction->key, nonce) == 1 &&
        EVP_DecryptUpdate(direction->context, NULL, &produced, aad, (int)aadLength) == 1 &&
        (!length || EVP_DecryptUpdate(direction->context, sealed, &produced, sealed, (int)length) == 1) &&
        EVP_CIPHER_CTX_ctrl(direction->context, EVP_CTRL_GCM_SET_TAG, 16, sealed + length) == 1 &&
        EVP_DecryptFinal_ex(direction->context, sealed + length, &produced) == 1;
}

static void OGCoreTLSClassicHeader(const OGCoreTLSDirection *direction, uint8_t type, size_t length, uint8_t header[13])
{
    for (int i = 0; i < 8; i++) header[i] = (uint8_t)(direction->sequence >> (56 - 8 * i));
    header[8] = type;
    header[9] = 3;
    header[10] = 3;
    header[11] = (uint8_t)(length >> 8);
    header[12] = (uint8_t)length;
}

static const EVP_MD *OGCoreTLSRecordDigest(const OGCoreTLSSuite *suite)
{
    return suite->macLength == 20 ? EVP_sha1() : EVP_sha256();
}

static int OGCoreTLSRecordMAC(const OGCoreTLSDirection *direction, uint8_t type, const uint8_t *plain, size_t length, uint8_t *out)
{
    uint8_t *covered = malloc(13 + length);
    int done;
    if (!covered) return 0;
    OGCoreTLSClassicHeader(direction, type, length, covered);
    memcpy(covered + 13, plain, length);
    done = OGCoreTLSMAC(OGCoreTLSRecordDigest(direction->suite), direction->macKey, direction->suite->macLength, covered, 13 + length, out);
    OPENSSL_cleanse(covered, 13 + length);
    free(covered);
    return done;
}

static size_t OGCoreTLSSeal(OGCoreTLSDirection *direction, uint8_t type, const uint8_t *plain, size_t length, uint8_t *record)
{
    uint8_t nonce[12], header[13];
    uint8_t *body = record + 5;
    size_t bodyLength = 0;
    record[0] = type;
    record[1] = 3;
    record[2] = 3;
    switch (direction->protection) {
        case OGCoreTLSProtectionNone:
            memcpy(body, plain, length);
            bodyLength = length;
            break;
        case OGCoreTLSProtectionModern: {
            uint8_t *inner = malloc(length + 1);
            int sealed;
            if (!inner) return 0;
            memcpy(inner, plain, length);
            inner[length] = type;
            bodyLength = length + 1 + 16;
            record[0] = OGCoreTLSRecordData;
            record[3] = (uint8_t)(bodyLength >> 8);
            record[4] = (uint8_t)bodyLength;
            OGCoreTLSNonce(direction, nonce);
            sealed = OGCoreTLSSealAEAD(direction, nonce, record, 5, inner, length + 1, body);
            OPENSSL_cleanse(inner, length + 1);
            free(inner);
            if (!sealed) return 0;
            break;
        }
        case OGCoreTLSProtectionCounter:
            memcpy(nonce, direction->iv, 4);
            for (int i = 0; i < 8; i++) nonce[4 + i] = (uint8_t)(direction->sequence >> (56 - 8 * i));
            memcpy(body, nonce + 4, 8);
            OGCoreTLSClassicHeader(direction, type, length, header);
            if (!OGCoreTLSSealAEAD(direction, nonce, header, sizeof(header), plain, length, body + 8)) return 0;
            bodyLength = 8 + length + 16;
            break;
        case OGCoreTLSProtectionStream:
            OGCoreTLSNonce(direction, nonce);
            OGCoreTLSClassicHeader(direction, type, length, header);
            if (!OGCoreTLSSealAEAD(direction, nonce, header, sizeof(header), plain, length, body)) return 0;
            bodyLength = length + 16;
            break;
        case OGCoreTLSProtectionBlock: {
            size_t macLength = direction->suite->macLength;
            size_t padded = (length + macLength + 16) / 16 * 16;
            uint8_t padding = (uint8_t)(padded - length - macLength - 1);
            uint8_t *block = malloc(padded);
            int produced = 0, sealed;
            if (!block) return 0;
            memcpy(block, plain, length);
            sealed = OGCoreTLSRecordMAC(direction, type, plain, length, block + length) && RAND_bytes(body, 16) == 1;
            memset(block + length + macLength, padding, padded - length - macLength);
            sealed = sealed && EVP_EncryptInit_ex(direction->context, OGCoreTLSBlockCipher(direction->suite), NULL, direction->key, body) == 1 &&
                EVP_CIPHER_CTX_set_padding(direction->context, 0) == 1 &&
                EVP_EncryptUpdate(direction->context, body + 16, &produced, block, (int)padded) == 1;
            OPENSSL_cleanse(block, padded);
            free(block);
            if (!sealed) return 0;
            bodyLength = 16 + padded;
            break;
        }
    }
    record[3] = (uint8_t)(bodyLength >> 8);
    record[4] = (uint8_t)bodyLength;
    direction->sequence++;
    return 5 + bodyLength;
}

static int OGCoreTLSOpen(OGCoreTLSDirection *direction, uint8_t *record, size_t bodyLength, uint8_t *type, uint8_t **plain, size_t *plainLength)
{
    uint8_t nonce[12], header[13];
    uint8_t *body = record + 5;
    *type = record[0];
    switch (direction->protection) {
        case OGCoreTLSProtectionNone:
            *plain = body;
            *plainLength = bodyLength;
            return bodyLength <= OGCoreTLSPlainLimit;
        case OGCoreTLSProtectionModern: {
            size_t length;
            if (record[0] != OGCoreTLSRecordData || bodyLength < 17) return 0;
            length = bodyLength - 16;
            OGCoreTLSNonce(direction, nonce);
            if (!OGCoreTLSOpenAEAD(direction, nonce, record, 5, body, length)) return 0;
            while (length && body[length - 1] == 0) length--;
            if (!length || length - 1 > OGCoreTLSPlainLimit) return 0;
            *type = body[length - 1];
            *plain = body;
            *plainLength = length - 1;
            break;
        }
        case OGCoreTLSProtectionCounter:
            if (bodyLength < 24) return 0;
            memcpy(nonce, direction->iv, 4);
            memcpy(nonce + 4, body, 8);
            OGCoreTLSClassicHeader(direction, record[0], bodyLength - 24, header);
            if (!OGCoreTLSOpenAEAD(direction, nonce, header, sizeof(header), body + 8, bodyLength - 24)) return 0;
            *plain = body + 8;
            *plainLength = bodyLength - 24;
            break;
        case OGCoreTLSProtectionStream:
            if (bodyLength < 16) return 0;
            OGCoreTLSNonce(direction, nonce);
            OGCoreTLSClassicHeader(direction, record[0], bodyLength - 16, header);
            if (!OGCoreTLSOpenAEAD(direction, nonce, header, sizeof(header), body, bodyLength - 16)) return 0;
            *plain = body;
            *plainLength = bodyLength - 16;
            break;
        case OGCoreTLSProtectionBlock: {
            size_t macLength = direction->suite->macLength, length, padding, contentLength;
            uint8_t expected[32];
            unsigned mismatch = 0;
            int produced = 0;
            if (bodyLength < 32 + macLength / 16 * 16 || bodyLength % 16) return 0;
            length = bodyLength - 16;
            if (EVP_DecryptInit_ex(direction->context, OGCoreTLSBlockCipher(direction->suite), NULL, direction->key, body) != 1 ||
                EVP_CIPHER_CTX_set_padding(direction->context, 0) != 1 ||
                EVP_DecryptUpdate(direction->context, body + 16, &produced, body + 16, (int)length) != 1) return 0;
            padding = body[16 + length - 1];
            if (padding + 1 + macLength > length) {
                padding = 0;
                mismatch = 1;
            }
            for (size_t i = 0; i < padding; i++) mismatch |= body[16 + length - 2 - i] ^ (uint8_t)padding;
            contentLength = length - padding - 1 - macLength;
            if (!OGCoreTLSRecordMAC(direction, record[0], body + 16, contentLength, expected)) return 0;
            mismatch |= (unsigned)CRYPTO_memcmp(expected, body + 16 + contentLength, macLength);
            if (mismatch) return 0;
            *plain = body + 16;
            *plainLength = contentLength;
            break;
        }
    }
    direction->sequence++;
    return *plainLength <= OGCoreTLSPlainLimit;
}

static int OGCoreTLSSendAll(OGCoreTLS *tls, const uint8_t *bytes, size_t length)
{
    size_t sent = 0;
    while (sent < length) {
        ssize_t count;
        if (tls->deadline) {
            struct pollfd item = {tls->fd, POLLOUT, 0};
            int64_t left = tls->deadline - OGCoreTLSNow();
            if (tls->cancelled && tls->cancelled(tls->cancelContext)) return 0;
            int wait = tls->cancelled && left > 150 ? 150 : (int)left;
            int ready = left > 0 ? poll(&item, 1, wait) : 0;
            if (ready == 0 && left > wait) continue;
            if (ready < 0 && errno == EINTR) continue;
            if (ready <= 0) return 0;
        }
        count = OGCoreSocketSend(tls->fd, bytes + sent, length - sent);
        if (count > 0) sent += (size_t)count;
        else if (count < 0 && errno == EINTR) continue;
        else return 0;
    }
    return 1;
}

static int OGCoreTLSSendRecords(OGCoreTLS *tls, uint8_t type, const uint8_t *bytes, size_t length)
{
    uint8_t *record = malloc(5 + OGCoreTLSRecordLimit);
    size_t offset = 0;
    int sent = record != NULL;
    while (sent && (offset < length || (!length && !offset))) {
        size_t chunk = length - offset > OGCoreTLSPlainLimit ? OGCoreTLSPlainLimit : length - offset;
        size_t sealed = OGCoreTLSSeal(&tls->outgoing, type, bytes + offset, chunk, record);
        sent = sealed && OGCoreTLSSendAll(tls, record, sealed);
        offset += chunk;
        if (!length) break;
    }
    free(record);
    if (!sent) tls->failed = 1;
    return sent;
}

static int OGCoreTLSSendAlert(OGCoreTLS *tls, uint8_t level, uint8_t description)
{
    uint8_t alert[2] = {level, description};
    int sent;
    pthread_mutex_lock(&tls->outgoingLock);
    sent = OGCoreTLSSendRecords(tls, OGCoreTLSRecordAlert, alert, sizeof(alert));
    pthread_mutex_unlock(&tls->outgoingLock);
    return sent;
}

static ssize_t OGCoreTLSFill(OGCoreTLS *tls)
{
    ssize_t count;
    if (tls->inputStart == tls->inputEnd) tls->inputStart = tls->inputEnd = 0;
    if (tls->inputStart && sizeof(tls->input) - tls->inputEnd < OGCoreTLSRecordLimit + 5) {
        memmove(tls->input, tls->input + tls->inputStart, tls->inputEnd - tls->inputStart);
        tls->inputEnd -= tls->inputStart;
        tls->inputStart = 0;
    }
    for (;;) {
        if (tls->deadline) {
            struct pollfd item = {tls->fd, POLLIN, 0};
            int64_t left = tls->deadline - OGCoreTLSNow();
            if (tls->cancelled && tls->cancelled(tls->cancelContext)) return OGCoreStreamAgain;
            int wait = tls->cancelled && left > 150 ? 150 : (int)left;
            int ready = left > 0 ? poll(&item, 1, wait) : 0;
            if (ready == 0 && left > wait) continue;
            if (ready < 0 && errno == EINTR) continue;
            if (ready <= 0) return OGCoreStreamAgain;
        }
        count = recv(tls->fd, tls->input + tls->inputEnd, sizeof(tls->input) - tls->inputEnd, 0);
        if (count < 0 && errno == EINTR) continue;
        break;
    }
    if (count > 0) tls->inputEnd += (size_t)count;
    return count;
}

static int OGCoreTLSNextRecord(OGCoreTLS *tls, uint8_t *type, uint8_t **plain, size_t *plainLength)
{
    size_t available = tls->inputEnd - tls->inputStart;
    uint8_t *record = tls->input + tls->inputStart;
    size_t bodyLength;
    if (available < 5) return 0;
    bodyLength = OGCoreTLSRead16(record + 3);
    if (record[1] != 3 || bodyLength > OGCoreTLSRecordLimit || record[0] < OGCoreTLSRecordChange || record[0] > OGCoreTLSRecordData) return -1;
    if (available < 5 + bodyLength) return 0;
    tls->inputStart += 5 + bodyLength;
    if (tls->openRecord) {
        size_t opened = tls->openRecord(tls->recordContext, record, 5 + bodyLength);
        if (opened < 5 || opened > 5 + bodyLength) return -1;
        bodyLength = opened - 5;
    }
    if (record[0] == OGCoreTLSRecordChange) {
        if (bodyLength != 1 || record[5] != 1) return -1;
        *type = OGCoreTLSRecordChange;
        *plain = record + 5;
        *plainLength = 1;
        return 1;
    }
    return OGCoreTLSOpen(&tls->incoming, record, bodyLength, type, plain, plainLength) ? 1 : -1;
}

static int OGCoreTLSFail(OGCoreTLSHandshake *handshake, OGCoreTLSStatus status)
{
    if (handshake->report->status == OGCoreTLSStatusOK) handshake->report->status = status;
    return 0;
}

static int OGCoreTLSReadRecord(OGCoreTLSHandshake *handshake, uint8_t *type, uint8_t **plain, size_t *length)
{
    OGCoreTLS *tls = handshake->tls;
    for (;;) {
        int taken = OGCoreTLSNextRecord(tls, type, plain, length);
        ssize_t filled;
        if (taken < 0) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
        if (taken > 0) {
            if (*type == OGCoreTLSRecordAlert) {
                handshake->report->alert = *length >= 2 ? (*plain)[1] : 0;
                return OGCoreTLSFail(handshake, OGCoreTLSStatusAlert);
            }
            return 1;
        }
        filled = OGCoreTLSFill(tls);
        if (filled == OGCoreStreamAgain) return OGCoreTLSFail(handshake, OGCoreTLSStatusTimeout);
        if (filled <= 0) return OGCoreTLSFail(handshake, OGCoreTLSStatusIO);
    }
}

static int OGCoreTLSNextMessage(OGCoreTLSHandshake *handshake, int acceptChange, uint8_t *type, const uint8_t **body, size_t *length)
{
    OGCoreTLS *tls = handshake->tls;
    for (;;) {
        size_t available = tls->handshake.length - tls->handshakeStart;
        const uint8_t *message = tls->handshake.data + tls->handshakeStart;
        uint8_t recordType;
        uint8_t *plain;
        size_t plainLength;
        if (available >= 4) {
            size_t bodyLength = OGCoreTLSRead24(message + 1);
            if (bodyLength > OGCoreTLSHandshakeLimit) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
            if (available >= 4 + bodyLength) {
                *type = message[0];
                *body = message + 4;
                *length = bodyLength;
                tls->handshakeStart += 4 + bodyLength;
                return 1;
            }
        }
        if (tls->handshakeStart == tls->handshake.length) tls->handshakeStart = tls->handshake.length = 0;
        if (!OGCoreTLSReadRecord(handshake, &recordType, &plain, &plainLength)) return 0;
        if (recordType == OGCoreTLSRecordChange) {
            if (tls->version == OGCoreTLSVersionClassic) {
                if (!acceptChange || tls->handshake.length != tls->handshakeStart) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
                *type = 0;
                *body = NULL;
                *length = 0;
                return 2;
            }
            continue;
        }
        if (recordType != OGCoreTLSRecordHandshake || !plainLength) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
        OGCoreTLSAppend(&tls->handshake, plain, plainLength);
        if (tls->handshake.failed) return OGCoreTLSFail(handshake, OGCoreTLSStatusMemory);
    }
}

static void OGCoreTLSRecordMessage(OGCoreTLSHandshake *handshake, uint8_t type, const uint8_t *body, size_t length)
{
    OGCoreTLSAppend8(&handshake->transcript, type);
    OGCoreTLSAppend24(&handshake->transcript, (uint32_t)length);
    OGCoreTLSAppend(&handshake->transcript, body, length);
}

static int OGCoreTLSExpect(OGCoreTLSHandshake *handshake, uint8_t expected, uint8_t *type, const uint8_t **body, size_t *length)
{
    if (OGCoreTLSNextMessage(handshake, 0, type, body, length) != 1) return 0;
    if (expected && *type != expected) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    return 1;
}

static int OGCoreTLSSendMessage(OGCoreTLSHandshake *handshake, uint8_t type, const uint8_t *body, size_t length)
{
    size_t start = handshake->transcript.length;
    OGCoreTLSRecordMessage(handshake, type, body, length);
    if (handshake->transcript.failed) return OGCoreTLSFail(handshake, OGCoreTLSStatusMemory);
    if (!OGCoreTLSSendRecords(handshake->tls, OGCoreTLSRecordHandshake, handshake->transcript.data + start, 4 + length))
        return OGCoreTLSFail(handshake, OGCoreTLSStatusIO);
    return 1;
}

static int OGCoreTLSSendChange(OGCoreTLSHandshake *handshake)
{
    static const uint8_t change[6] = {OGCoreTLSRecordChange, 3, 3, 0, 1, 1};
    handshake->changeSent = 1;
    return OGCoreTLSSendAll(handshake->tls, change, sizeof(change)) ? 1 : OGCoreTLSFail(handshake, OGCoreTLSStatusIO);
}

static const char *OGCoreTLSCurveName(uint16_t group)
{
    return group == OGCoreTLSGroupP256 ? "P-256" : group == OGCoreTLSGroupP384 ? "P-384" : group == OGCoreTLSGroupP521 ? "P-521" : NULL;
}

static int OGCoreTLSCurveGenerate(OGCoreTLSHandshake *handshake, uint16_t group)
{
    const char *name = OGCoreTLSCurveName(group);
    unsigned char *encoded = NULL;
    size_t length;
    if (!name) return 0;
    if (handshake->curveKey && handshake->curveGroup == group) return 1;
    EVP_PKEY_free(handshake->curveKey);
    handshake->curveKey = EVP_PKEY_Q_keygen(NULL, NULL, "EC", name);
    if (!handshake->curveKey) return 0;
    length = EVP_PKEY_get1_encoded_public_key(handshake->curveKey, &encoded);
    if (!length || length > sizeof(handshake->curvePublic)) {
        OPENSSL_free(encoded);
        return 0;
    }
    memcpy(handshake->curvePublic, encoded, length);
    handshake->curvePublicLength = length;
    handshake->curveGroup = group;
    OPENSSL_free(encoded);
    return 1;
}

static int OGCoreTLSCurveAgree(OGCoreTLSHandshake *handshake, const uint8_t *peer, size_t peerLength)
{
    EVP_PKEY *peerKey = EVP_PKEY_new();
    EVP_PKEY_CTX *context = NULL;
    size_t length = sizeof(handshake->shared);
    int agreed = peerKey && EVP_PKEY_copy_parameters(peerKey, handshake->curveKey) == 1 &&
        EVP_PKEY_set1_encoded_public_key(peerKey, peer, peerLength) == 1 &&
        (context = EVP_PKEY_CTX_new(handshake->curveKey, NULL)) && EVP_PKEY_derive_init(context) == 1 &&
        EVP_PKEY_derive_set_peer(context, peerKey) == 1 && EVP_PKEY_derive(context, handshake->shared, &length) == 1;
    if (agreed) handshake->sharedLength = length;
    EVP_PKEY_CTX_free(context);
    EVP_PKEY_free(peerKey);
    return agreed;
}

static int OGCoreTLSAgree(OGCoreTLSHandshake *handshake, uint16_t group, const uint8_t *peer, size_t peerLength)
{
    static const uint8_t zero[32] = {0};
    if (group == OGCoreTLSGroupX25519 && peerLength == 32) {
        crypto_x25519(handshake->shared, handshake->x25519Private, peer);
        handshake->sharedLength = 32;
        return crypto_verify32(handshake->shared, zero) != 0;
    }
    if (group == OGCoreTLSGroupHybrid && peerLength == VL_MLKEM_CIPHER_BYTES + 32 && handshake->hybridPrivate) {
        if (!VLMLKEMDecapsulate(handshake->shared, peer, handshake->hybridPrivate)) return 0;
        crypto_x25519(handshake->shared + 32, handshake->x25519Private, peer + VL_MLKEM_CIPHER_BYTES);
        handshake->sharedLength = 64;
        return crypto_verify32(handshake->shared + 32, zero) != 0;
    }
    if (OGCoreTLSCurveName(group) && handshake->curveKey && handshake->curveGroup == group) return OGCoreTLSCurveAgree(handshake, peer, peerLength);
    return 0;
}

static int OGCoreTLSSchemeOffered(const OGCoreTLSHandshake *handshake, uint16_t scheme)
{
    for (size_t i = 0; i < handshake->plan.signatureCount; i++) {
        if (handshake->plan.signatures[i] == scheme) return 1;
    }
    return 0;
}

static int OGCoreTLSVerifySignature(EVP_PKEY *key, uint16_t scheme, int modern, const uint8_t *message, size_t messageLength,
                                    const uint8_t *signature, size_t signatureLength)
{
    const EVP_MD *digest = NULL;
    int base = EVP_PKEY_get_base_id(key), probabilistic = 0, expected = EVP_PKEY_RSA;
    EVP_MD_CTX *context;
    EVP_PKEY_CTX *parameters = NULL;
    int verified;
    switch (scheme) {
        case 0x0401: digest = EVP_sha256(); break;
        case 0x0501: digest = EVP_sha384(); break;
        case 0x0601: digest = EVP_sha512(); break;
        case 0x0201: digest = EVP_sha1(); break;
        case 0x0403: digest = EVP_sha256(); expected = EVP_PKEY_EC; break;
        case 0x0503: digest = EVP_sha384(); expected = EVP_PKEY_EC; break;
        case 0x0603: digest = EVP_sha512(); expected = EVP_PKEY_EC; break;
        case 0x0203: digest = EVP_sha1(); expected = EVP_PKEY_EC; break;
        case 0x0804: digest = EVP_sha256(); probabilistic = 1; break;
        case 0x0805: digest = EVP_sha384(); probabilistic = 1; break;
        case 0x0806: digest = EVP_sha512(); probabilistic = 1; break;
        case 0x0809: digest = EVP_sha256(); probabilistic = 1; expected = EVP_PKEY_RSA_PSS; break;
        case 0x080a: digest = EVP_sha384(); probabilistic = 1; expected = EVP_PKEY_RSA_PSS; break;
        case 0x080b: digest = EVP_sha512(); probabilistic = 1; expected = EVP_PKEY_RSA_PSS; break;
        case 0x0807: expected = EVP_PKEY_ED25519; break;
        default: return 0;
    }
    if (base != expected) return 0;
    if (modern && (scheme == 0x0201 || scheme == 0x0203 || scheme == 0x0401 || scheme == 0x0501 || scheme == 0x0601)) return 0;
    context = EVP_MD_CTX_new();
    verified = context && EVP_DigestVerifyInit(context, &parameters, digest, NULL, key) == 1;
    if (verified && probabilistic) {
        verified = EVP_PKEY_CTX_set_rsa_padding(parameters, RSA_PKCS1_PSS_PADDING) == 1 &&
            EVP_PKEY_CTX_set_rsa_pss_saltlen(parameters, RSA_PSS_SALTLEN_DIGEST) == 1 &&
            EVP_PKEY_CTX_set_rsa_mgf1_md(parameters, digest) == 1;
    }
    verified = verified && EVP_DigestVerify(context, signature, signatureLength, message, messageLength) == 1;
    EVP_MD_CTX_free(context);
    return verified;
}

static int OGCoreTLSRealityCertificate(OGCoreTLSHandshake *handshake)
{
    uint8_t publicKey[32], expected[64];
    size_t publicLength = sizeof(publicKey);
    const ASN1_BIT_STRING *signature = NULL;
    const X509_ALGOR *algorithm = NULL;
    EVP_PKEY *key = X509_get0_pubkey(handshake->leaf);
    if (!key || EVP_PKEY_get_base_id(key) != EVP_PKEY_ED25519 ||
        EVP_PKEY_get_raw_public_key(key, publicKey, &publicLength) != 1 || publicLength != sizeof(publicKey)) return 0;
    X509_get0_signature(&signature, &algorithm, handshake->leaf);
    if (!signature || ASN1_STRING_length(signature) != (int)sizeof(expected) ||
        !OGCoreTLSMAC(EVP_sha512(), handshake->authentication, sizeof(handshake->authentication), publicKey, sizeof(publicKey), expected)) return 0;
    return CRYPTO_memcmp(expected, ASN1_STRING_get0_data(signature), sizeof(expected)) == 0;
}

static int OGCoreTLSNumericName(const char *name)
{
    int digitsOnly = 1;
    if (strchr(name, ':')) return 1;
    for (const char *cursor = name; *cursor; cursor++) {
        if ((*cursor < '0' || *cursor > '9') && *cursor != '.') digitsOnly = 0;
    }
    return digitsOnly;
}

static int OGCoreTLSAcceptChain(OGCoreTLSHandshake *handshake, const uint8_t *const *certificates, const size_t *lengths, size_t count)
{
    const OGCoreTLSOptions *options = handshake->options;
    OGCoreTLSReport *report = handshake->report;
    STACK_OF(X509) *chain = sk_X509_new_null();
    X509_STORE_CTX *context = NULL;
    X509_STORE *empty = NULL;
    unsigned digestLength = 0;
    int accepted = 0;
    if (!chain || !count) goto done;
    for (size_t i = 0; i < count; i++) {
        const unsigned char *cursor = certificates[i];
        X509 *certificate = d2i_X509(NULL, &cursor, (long)lengths[i]);
        if (!certificate || cursor != certificates[i] + lengths[i]) {
            X509_free(certificate);
            OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
            goto done;
        }
        if (i == 0) handshake->leaf = certificate;
        else if (!sk_X509_push(chain, certificate)) {
            X509_free(certificate);
            OGCoreTLSFail(handshake, OGCoreTLSStatusMemory);
            goto done;
        }
    }
    if (EVP_Digest(certificates[0], lengths[0], report->certificate, &digestLength, EVP_sha256(), NULL) == 1) report->certificateKnown = 1;
    handshake->peerKey = X509_get_pubkey(handshake->leaf);
    if (!handshake->peerKey) {
        OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
        goto done;
    }
    if (options->peerPublicKey) {
        accepted = OGCoreTLSIdentityMatches(handshake->peerKey, options->peerPublicKey, options->peerPublicKeyLength);
        report->verified = accepted;
        report->verification = accepted ? X509_V_OK : X509_V_ERR_CERT_REJECTED;
        if (!accepted) OGCoreTLSFail(handshake, OGCoreTLSStatusCertificate);
        goto done;
    }
    if (options->realityKey) {
        handshake->authenticated = OGCoreTLSRealityCertificate(handshake);
        accepted = handshake->authenticated;
        if (!accepted) OGCoreTLSFail(handshake, OGCoreTLSStatusIdentity);
        goto done;
    }
    context = X509_STORE_CTX_new();
    if (!options->trust) empty = X509_STORE_new();
    if (!context || (!options->trust && !empty) ||
        X509_STORE_CTX_init(context, options->trust ? options->trust->store : empty, handshake->leaf, chain) != 1) {
        OGCoreTLSFail(handshake, OGCoreTLSStatusMemory);
        goto done;
    }
    {
        X509_VERIFY_PARAM *parameters = X509_STORE_CTX_get0_param(context);
        const char *name = options->certificateName ? options->certificateName : options->serverName ? options->serverName : "";
        int named;
        X509_STORE_CTX_set_default(context, "ssl_server");
        X509_VERIFY_PARAM_set_hostflags(parameters, X509_CHECK_FLAG_NO_PARTIAL_WILDCARDS);
        named = OGCoreTLSNumericName(name) ? X509_VERIFY_PARAM_set1_ip_asc(parameters, name) == 1 : X509_VERIFY_PARAM_set1_host(parameters, name, 0) == 1;
        report->verified = named && name[0] && X509_verify_cert(context) == 1;
        report->verification = report->verified ? X509_V_OK : named && name[0] ? X509_STORE_CTX_get_error(context) : X509_V_ERR_HOSTNAME_MISMATCH;
    }
    accepted = report->verified || options->insecure;
    if (!accepted) OGCoreTLSFail(handshake, OGCoreTLSStatusCertificate);
done:
    X509_STORE_CTX_free(context);
    X509_STORE_free(empty);
    sk_X509_pop_free(chain, X509_free);
    return accepted;
}

static int OGCoreTLSDelegate(OGCoreTLSHandshake *handshake, const uint8_t *leaf, size_t leafLength, const uint8_t *credential, size_t length)
{
    static const char context[] = "TLS, server delegated credentials";
    static const char usage[] = "1.3.6.1.4.1.44363.44";
    OGCoreTLSBuffer covered = {NULL, 0, 0, 0};
    ASN1_OBJECT *object = OBJ_txt2obj(usage, 1);
    const ASN1_TIME *issued = X509_get0_notBefore(handshake->leaf);
    const unsigned char *cursor;
    EVP_PKEY *delegated = NULL;
    uint32_t lifetime;
    uint16_t expected, scheme;
    size_t keyLength, signatureLength;
    struct tm issuedTime;
    time_t expires, now = time(NULL);
    int accepted = 0;
    memset(&issuedTime, 0, sizeof(issuedTime));
    if (!object || X509_get_ext_by_OBJ(handshake->leaf, object, -1) < 0 || !(X509_get_key_usage(handshake->leaf) & KU_DIGITAL_SIGNATURE)) goto done;
    if (length < 4 + 2 + 3) goto done;
    lifetime = ((uint32_t)credential[0] << 24) | ((uint32_t)credential[1] << 16) | ((uint32_t)credential[2] << 8) | credential[3];
    expected = OGCoreTLSRead16(credential + 4);
    keyLength = OGCoreTLSRead24(credential + 6);
    if (length < 9 + keyLength + 4) goto done;
    scheme = OGCoreTLSRead16(credential + 9 + keyLength);
    signatureLength = OGCoreTLSRead16(credential + 11 + keyLength);
    if (length != 13 + keyLength + signatureLength || !issued || ASN1_TIME_to_tm(issued, &issuedTime) != 1) goto done;
    expires = timegm(&issuedTime) + (time_t)lifetime;
    if (expires <= now || expires > now + 7 * 86400 + 300 || !OGCoreTLSSchemeOffered(handshake, scheme)) goto done;
    for (int i = 0; i < 64; i++) OGCoreTLSAppend8(&covered, 0x20);
    OGCoreTLSAppend(&covered, context, sizeof(context));
    OGCoreTLSAppend(&covered, leaf, leafLength);
    OGCoreTLSAppend(&covered, credential, 9 + keyLength);
    OGCoreTLSAppend16(&covered, scheme);
    if (covered.failed || !OGCoreTLSVerifySignature(handshake->peerKey, scheme, 1, covered.data, covered.length,
                                                   credential + 13 + keyLength, signatureLength)) goto done;
    cursor = credential + 9;
    delegated = d2i_PUBKEY(NULL, &cursor, (long)keyLength);
    if (!delegated || cursor != credential + 9 + keyLength) goto done;
    EVP_PKEY_free(handshake->peerKey);
    handshake->peerKey = delegated;
    handshake->peerScheme = expected;
    delegated = NULL;
    accepted = 1;
done:
    EVP_PKEY_free(delegated);
    ASN1_OBJECT_free(object);
    OGCoreTLSRelease(&covered);
    return accepted;
}

static int OGCoreTLSPrepareKeys(OGCoreTLSHandshake *handshake)
{
    const OGCoreTLSHelloPlan *plan = &handshake->plan;
    if (RAND_bytes(handshake->x25519Private, sizeof(handshake->x25519Private)) != 1) return 0;
    crypto_x25519_public_key(handshake->x25519Public, handshake->x25519Private);
    if (OGCoreTLSHelloPlanOffersShare(plan, OGCoreTLSGroupHybrid)) {
        handshake->hybridPrivate = malloc(VL_MLKEM_PRIVATE_BYTES);
        handshake->hybridPublic = malloc(VL_MLKEM_PUBLIC_BYTES);
        if (!handshake->hybridPrivate || !handshake->hybridPublic || !VLMLKEMKeyPair(handshake->hybridPublic, handshake->hybridPrivate)) return 0;
    }
    if (OGCoreTLSHelloPlanOffersShare(plan, OGCoreTLSGroupP256) && !OGCoreTLSCurveGenerate(handshake, OGCoreTLSGroupP256)) return 0;
    return 1;
}

static int OGCoreTLSSealIdentity(OGCoreTLSHandshake *handshake, uint8_t *hello, size_t helloLength, size_t sessionOffset)
{
    static const uint8_t release[3] = {26, 9, 9};
    static const uint8_t zero[32] = {0};
    const OGCoreTLSOptions *options = handshake->options;
    uint8_t shared[32], extracted[32], block[16], sealed[32];
    unsigned extractedLength = 0;
    uint8_t info[8] = {'R', 'E', 'A', 'L', 'I', 'T', 'Y', 1};
    uint32_t now = (uint32_t)time(NULL);
    EVP_CIPHER_CTX *context;
    int produced = 0, done;
    crypto_x25519(shared, handshake->x25519Private, options->realityKey);
    if (crypto_verify32(shared, zero) == 0) return 0;
    if (!HMAC(EVP_sha256(), handshake->plan.random, 20, shared, sizeof(shared), extracted, &extractedLength) ||
        !OGCoreTLSMAC(EVP_sha256(), extracted, sizeof(extracted), info, sizeof(info), handshake->authentication)) return 0;
    memcpy(block, options->realityVersion ? options->realityVersion : release, 3);
    block[3] = 0;
    block[4] = (uint8_t)(now >> 24);
    block[5] = (uint8_t)(now >> 16);
    block[6] = (uint8_t)(now >> 8);
    block[7] = (uint8_t)now;
    memcpy(block + 8, options->realityShortID, 8);
    memset(hello + sessionOffset, 0, 32);
    context = EVP_CIPHER_CTX_new();
    done = context && EVP_EncryptInit_ex(context, EVP_aes_256_gcm(), NULL, NULL, NULL) == 1 &&
        EVP_CIPHER_CTX_ctrl(context, EVP_CTRL_GCM_SET_IVLEN, 12, NULL) == 1 &&
        EVP_EncryptInit_ex(context, NULL, NULL, handshake->authentication, handshake->plan.random + 20) == 1 &&
        EVP_EncryptUpdate(context, NULL, &produced, hello, (int)helloLength) == 1 &&
        EVP_EncryptUpdate(context, sealed, &produced, block, sizeof(block)) == 1 &&
        EVP_EncryptFinal_ex(context, sealed + 16, &produced) == 1 &&
        EVP_CIPHER_CTX_ctrl(context, EVP_CTRL_GCM_GET_TAG, 16, sealed + 16) == 1;
    EVP_CIPHER_CTX_free(context);
    OPENSSL_cleanse(shared, sizeof(shared));
    OPENSSL_cleanse(extracted, sizeof(extracted));
    if (!done) return 0;
    memcpy(hello + sessionOffset, sealed, sizeof(sealed));
    memcpy(handshake->plan.sessionID, sealed, sizeof(sealed));
    return 1;
}

static int OGCoreTLSSignHello(OGCoreTLSHandshake *handshake, uint8_t *hello, size_t length, size_t sessionOffset)
{
    size_t sessionLength = handshake->plan.sessionIDLength;
    if (sessionLength != sizeof(handshake->plan.sessionID) || sessionOffset + sessionLength > length ||
        !handshake->options->signHello(handshake->options->recordContext, hello, length, sessionOffset)) return 0;
    memcpy(handshake->plan.sessionID, hello + sessionOffset, sessionLength);
    return 1;
}

static int OGCoreTLSSendHello(OGCoreTLSHandshake *handshake, uint16_t retryGroup, const uint8_t *cookie, size_t cookieLength)
{
    OGCoreTLSHelloKeys keys;
    uint8_t *hello, *record;
    size_t length = 0, sessionOffset = 0;
    int sent;
    memset(&keys, 0, sizeof(keys));
    keys.serverName = handshake->options->serverName;
    keys.names = handshake->names;
    keys.nameCount = handshake->nameCount;
    keys.x25519 = handshake->x25519Public;
    keys.hybrid = handshake->hybridPublic;
    keys.p256 = handshake->curvePublic;
    keys.cookie = cookie;
    keys.cookieLength = cookieLength;
    if (retryGroup) {
        keys.retryGroup = retryGroup;
        if (retryGroup == OGCoreTLSGroupX25519) {
            keys.retryShare = handshake->x25519Public;
            keys.retryShareLength = 32;
        } else {
            if (!OGCoreTLSCurveGenerate(handshake, retryGroup)) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
            keys.retryShare = handshake->curvePublic;
            keys.retryShareLength = handshake->curvePublicLength;
        }
    }
    hello = OGCoreTLSHelloBuild(&handshake->plan, &keys, &length, &sessionOffset);
    if (!hello || length > OGCoreTLSPlainLimit) {
        free(hello);
        return OGCoreTLSFail(handshake, OGCoreTLSStatusMemory);
    }
    if (handshake->options->realityKey && !retryGroup && !OGCoreTLSSealIdentity(handshake, hello, length, sessionOffset)) {
        free(hello);
        return OGCoreTLSFail(handshake, OGCoreTLSStatusIdentity);
    }
    if (handshake->options->signHello && !retryGroup && !OGCoreTLSSignHello(handshake, hello, length, sessionOffset)) {
        free(hello);
        return OGCoreTLSFail(handshake, OGCoreTLSStatusIdentity);
    }
    OGCoreTLSAppend(&handshake->transcript, hello, length);
    record = malloc(5 + length);
    sent = record != NULL;
    if (sent) {
        record[0] = OGCoreTLSRecordHandshake;
        record[1] = 3;
        record[2] = retryGroup || cookieLength ? 3 : 1;
        record[3] = (uint8_t)(length >> 8);
        record[4] = (uint8_t)length;
        memcpy(record + 5, hello, length);
        sent = OGCoreTLSSendAll(handshake->tls, record, 5 + length);
    }
    free(record);
    free(hello);
    if (handshake->transcript.failed) return OGCoreTLSFail(handshake, OGCoreTLSStatusMemory);
    return sent ? 1 : OGCoreTLSFail(handshake, OGCoreTLSStatusIO);
}

typedef struct {
    uint16_t cipher;
    uint16_t version;
    uint16_t group;
    const uint8_t *share;
    size_t shareLength;
    const uint8_t *cookie;
    size_t cookieLength;
    int retry;
    int echoed;
    int extendedMaster;
    int ticket;
    const uint8_t *name;
    size_t nameLength;
} OGCoreTLSServerHello;

static int OGCoreTLSParseServerHello(OGCoreTLSHandshake *handshake, const uint8_t *body, size_t length, OGCoreTLSServerHello *hello)
{
    static const uint8_t retryRandom[32] = {
        0xcf, 0x21, 0xad, 0x74, 0xe5, 0x9a, 0x61, 0x11, 0xbe, 0x1d, 0x8c, 0x02, 0x1e, 0x65, 0xb8, 0x91,
        0xc2, 0xa2, 0x11, 0x16, 0x7a, 0xbb, 0x8c, 0x5e, 0x07, 0x9e, 0x09, 0xe2, 0xc8, 0xa8, 0x33, 0x9c
    };
    size_t offset = 0, sessionLength, end;
    memset(hello, 0, sizeof(*hello));
    if (length < 2 + 32 + 1) return 0;
    hello->version = OGCoreTLSRead16(body);
    memcpy(handshake->serverRandom, body + 2, 32);
    hello->retry = memcmp(body + 2, retryRandom, 32) == 0;
    offset = 34;
    sessionLength = body[offset++];
    if (sessionLength > 32 || offset + sessionLength + 3 > length) return 0;
    hello->echoed = sessionLength == handshake->plan.sessionIDLength &&
        CRYPTO_memcmp(body + offset, handshake->plan.sessionID, sessionLength) == 0;
    offset += sessionLength;
    hello->cipher = OGCoreTLSRead16(body + offset);
    if (body[offset + 2] != 0) return 0;
    offset += 3;
    if (offset == length) return hello->version == OGCoreTLSVersionClassic;
    if (offset + 2 > length) return 0;
    end = offset + 2 + OGCoreTLSRead16(body + offset);
    offset += 2;
    if (end != length) return 0;
    while (offset + 4 <= end) {
        uint16_t type = OGCoreTLSRead16(body + offset);
        size_t size = OGCoreTLSRead16(body + offset + 2);
        const uint8_t *data = body + offset + 4;
        offset += 4;
        if (offset + size > end) return 0;
        if (type == 43) {
            if (size != 2) return 0;
            hello->version = OGCoreTLSRead16(data);
        } else if (type == 51) {
            if (size < 2) return 0;
            hello->group = OGCoreTLSRead16(data);
            if (size >= 4) {
                hello->shareLength = OGCoreTLSRead16(data + 2);
                if (size != 4 + hello->shareLength) return 0;
                hello->share = data + 4;
            } else if (size != 2) return 0;
        } else if (type == 44) {
            if (size < 2 || OGCoreTLSRead16(data) != size - 2) return 0;
            hello->cookie = data + 2;
            hello->cookieLength = size - 2;
        } else if (type == 23) {
            hello->extendedMaster = 1;
        } else if (type == 35) {
            hello->ticket = 1;
        } else if (type == 16) {
            if (size < 4 || OGCoreTLSRead16(data) != size - 2 || data[2] != size - 3) return 0;
            hello->name = data + 3;
            hello->nameLength = data[2];
        } else if (type == 0xff01) {
            if (size != 1 || data[0] != 0) return 0;
        }
        offset += size;
    }
    if (offset != end) return 0;
    return hello->version != OGCoreTLSVersionModern || hello->echoed;
}

static void OGCoreTLSAcceptName(OGCoreTLSHandshake *handshake, const uint8_t *name, size_t length)
{
    if (!name || length >= sizeof(handshake->report->name)) return;
    for (size_t i = 0; i < handshake->nameCount; i++) {
        if (strlen(handshake->names[i]) == length && memcmp(handshake->names[i], name, length) == 0) {
            memcpy(handshake->report->name, name, length);
            handshake->report->name[length] = 0;
            return;
        }
    }
}

static int OGCoreTLSTranscriptHash(OGCoreTLSHandshake *handshake, uint8_t *out)
{
    return OGCoreTLSHash(handshake->tls->suite, handshake->transcript.data, handshake->transcript.length, out);
}

static int OGCoreTLSModernSecrets(OGCoreTLSHandshake *handshake)
{
    const OGCoreTLSSuite *suite = handshake->tls->suite;
    size_t hashLength = OGCoreTLSDigestLength(suite);
    uint8_t zeros[OGCoreTLSHashLimit] = {0}, early[OGCoreTLSHashLimit], empty[OGCoreTLSHashLimit], derived[OGCoreTLSHashLimit], hash[OGCoreTLSHashLimit];
    int derivedAll = OGCoreTLSMAC(OGCoreTLSDigest(suite), zeros, hashLength, zeros, hashLength, early) &&
        OGCoreTLSHash(suite, NULL, 0, empty) &&
        OGCoreTLSExpand(suite, early, "derived", empty, hashLength, derived, hashLength) &&
        OGCoreTLSMAC(OGCoreTLSDigest(suite), derived, hashLength, handshake->shared, handshake->sharedLength, handshake->handshakeSecret) &&
        OGCoreTLSTranscriptHash(handshake, hash) &&
        OGCoreTLSExpand(suite, handshake->handshakeSecret, "c hs traffic", hash, hashLength, handshake->clientSecret, hashLength) &&
        OGCoreTLSExpand(suite, handshake->handshakeSecret, "s hs traffic", hash, hashLength, handshake->serverSecret, hashLength) &&
        OGCoreTLSExpand(suite, handshake->handshakeSecret, "derived", empty, hashLength, derived, hashLength) &&
        OGCoreTLSMAC(OGCoreTLSDigest(suite), derived, hashLength, zeros, hashLength, handshake->master) &&
        OGCoreTLSDirectionModern(&handshake->tls->incoming, suite, handshake->serverSecret);
    OPENSSL_cleanse(early, sizeof(early));
    OPENSSL_cleanse(derived, sizeof(derived));
    OPENSSL_cleanse(handshake->shared, sizeof(handshake->shared));
    return derivedAll;
}

static int OGCoreTLSFinishedValue(OGCoreTLSHandshake *handshake, const uint8_t *secret, uint8_t *out)
{
    const OGCoreTLSSuite *suite = handshake->tls->suite;
    size_t hashLength = OGCoreTLSDigestLength(suite);
    uint8_t key[OGCoreTLSHashLimit], hash[OGCoreTLSHashLimit];
    int done = OGCoreTLSExpand(suite, secret, "finished", NULL, 0, key, hashLength) && OGCoreTLSTranscriptHash(handshake, hash) &&
        OGCoreTLSMAC(OGCoreTLSDigest(suite), key, hashLength, hash, hashLength, out);
    OPENSSL_cleanse(key, sizeof(key));
    return done;
}

static int OGCoreTLSModernCertificate(OGCoreTLSHandshake *handshake, const uint8_t *body, size_t length)
{
    const uint8_t *certificates[OGCoreTLSCertificateLimit];
    size_t lengths[OGCoreTLSCertificateLimit], count = 0, offset, end;
    const uint8_t *credential = NULL;
    size_t credentialLength = 0;
    if (length < 4 || body[0] != 0) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    end = 4 + OGCoreTLSRead24(body + 1);
    if (end != length) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    offset = 4;
    while (offset < end) {
        size_t size, extensionsEnd;
        if (offset + 3 > end) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
        size = OGCoreTLSRead24(body + offset);
        offset += 3;
        if (!size || offset + size + 2 > end || count == OGCoreTLSCertificateLimit) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
        certificates[count] = body + offset;
        lengths[count] = size;
        offset += size;
        extensionsEnd = offset + 2 + OGCoreTLSRead16(body + offset);
        offset += 2;
        if (extensionsEnd > end) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
        while (offset + 4 <= extensionsEnd) {
            uint16_t type = OGCoreTLSRead16(body + offset);
            size_t extensionLength = OGCoreTLSRead16(body + offset + 2);
            if (offset + 4 + extensionLength > extensionsEnd) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
            if (type == 34 && count == 0) {
                credential = body + offset + 4;
                credentialLength = extensionLength;
            }
            offset += 4 + extensionLength;
        }
        if (offset != extensionsEnd) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
        count++;
    }
    if (!count) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    if (!OGCoreTLSAcceptChain(handshake, certificates, lengths, count)) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    if (credential && (!OGCoreTLSHelloPlanOffersExtension(&handshake->plan, 34) ||
                       !OGCoreTLSDelegate(handshake, certificates[0], lengths[0], credential, credentialLength)))
        return OGCoreTLSFail(handshake, OGCoreTLSStatusCertificate);
    return 1;
}

static int OGCoreTLSInflateCertificate(OGCoreTLSHandshake *handshake, const uint8_t *body, size_t length)
{
    uint16_t algorithm;
    size_t expanded, packed;
    uint8_t *plain;
    int offered = 0, inflated = 0, accepted;
    if (length < 8) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    algorithm = OGCoreTLSRead16(body);
    expanded = OGCoreTLSRead24(body + 2);
    packed = OGCoreTLSRead24(body + 5);
    for (size_t i = 0; i < handshake->plan.compressionCount; i++) offered |= handshake->plan.compressions[i] == algorithm;
    if (!offered || packed != length - 8 || !expanded || expanded > OGCoreTLSHandshakeLimit) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    plain = malloc(expanded);
    if (!plain) return OGCoreTLSFail(handshake, OGCoreTLSStatusMemory);
    if (algorithm == 1) {
        uLongf produced = (uLongf)expanded;
        inflated = uncompress(plain, &produced, body + 8, (uLong)packed) == Z_OK && produced == expanded;
    } else if (algorithm == 2) {
        inflated = OGCoreBrotliDecode(body + 8, packed, plain, expanded);
    }
    accepted = inflated ? OGCoreTLSModernCertificate(handshake, plain, expanded) : OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    free(plain);
    return accepted;
}

static int OGCoreTLSModernVerify(OGCoreTLSHandshake *handshake, const uint8_t *body, size_t length)
{
    static const char context[] = "TLS 1.3, server CertificateVerify";
    uint8_t content[64 + sizeof(context) + OGCoreTLSHashLimit];
    size_t hashLength = OGCoreTLSDigestLength(handshake->tls->suite);
    uint16_t scheme;
    if (length < 4 || OGCoreTLSRead16(body + 2) != length - 4 || !handshake->peerKey) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    scheme = OGCoreTLSRead16(body);
    if (handshake->peerScheme && handshake->peerScheme != scheme) return OGCoreTLSFail(handshake, OGCoreTLSStatusCertificate);
    if (!handshake->options->realityKey && !OGCoreTLSSchemeOffered(handshake, scheme)) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    memset(content, 0x20, 64);
    memcpy(content + 64, context, sizeof(context));
    if (!OGCoreTLSTranscriptHash(handshake, content + 64 + sizeof(context))) return OGCoreTLSFail(handshake, OGCoreTLSStatusMemory);
    if (!OGCoreTLSVerifySignature(handshake->peerKey, scheme, 1, content, 64 + sizeof(context) + hashLength, body + 4, length - 4))
        return OGCoreTLSFail(handshake, handshake->options->realityKey ? OGCoreTLSStatusIdentity : OGCoreTLSStatusCertificate);
    return 1;
}

static int OGCoreTLSModernExtensions(OGCoreTLSHandshake *handshake, const uint8_t *body, size_t length)
{
    size_t offset = 2;
    if (length < 2 || OGCoreTLSRead16(body) != length - 2) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    while (offset + 4 <= length) {
        uint16_t type = OGCoreTLSRead16(body + offset);
        size_t size = OGCoreTLSRead16(body + offset + 2);
        const uint8_t *data = body + offset + 4;
        if (offset + 4 + size > length) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
        if (type == 16) {
            if (size < 4 || OGCoreTLSRead16(data) != size - 2 || data[2] != size - 3) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
            OGCoreTLSAcceptName(handshake, data + 3, data[2]);
        } else if (handshake->plan.settingsCodepoint && type == handshake->plan.settingsCodepoint) {
            handshake->settingsAccepted = 1;
        }
        offset += 4 + size;
    }
    return offset == length ? 1 : OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
}

static int OGCoreTLSSendClientIdentity(OGCoreTLSHandshake *handshake)
{
    const OGCoreTLSOptions *options = handshake->options;
    OGCoreTLSBuffer certificate = {NULL, 0, 0, 0};
    uint8_t hash[OGCoreTLSHashLimit], verify[4 + OGCoreTLSIdentitySignatureLimit];
    size_t signatureLength = 0, hashLength = OGCoreTLSDigestLength(handshake->tls->suite);
    uint16_t scheme;
    int sent;
    OGCoreTLSAppend8(&certificate, (uint8_t)handshake->requestContextLength);
    OGCoreTLSAppend(&certificate, handshake->requestContext, handshake->requestContextLength);
    if (options->clientKey && options->clientCertificateLength) {
        OGCoreTLSAppend24(&certificate, (uint32_t)(3 + options->clientCertificateLength + 2));
        OGCoreTLSAppend24(&certificate, (uint32_t)options->clientCertificateLength);
        OGCoreTLSAppend(&certificate, options->clientCertificate, options->clientCertificateLength);
        OGCoreTLSAppend16(&certificate, 0);
    } else {
        OGCoreTLSAppend24(&certificate, 0);
    }
    if (certificate.failed) {
        OGCoreTLSRelease(&certificate);
        return OGCoreTLSFail(handshake, OGCoreTLSStatusMemory);
    }
    sent = OGCoreTLSSendMessage(handshake, OGCoreTLSMessageCertificate, certificate.data, certificate.length);
    OGCoreTLSRelease(&certificate);
    if (!sent) return 0;
    if (!options->clientKey || !options->clientCertificateLength) return 1;
    scheme = OGCoreTLSIdentityScheme(options->clientKey);
    if (!OGCoreTLSTranscriptHash(handshake, hash) ||
        !OGCoreTLSIdentitySign(options->clientKey, scheme, hash, hashLength, verify + 4, OGCoreTLSIdentitySignatureLimit, &signatureLength))
        return OGCoreTLSFail(handshake, OGCoreTLSStatusIdentity);
    verify[0] = (uint8_t)(scheme >> 8);
    verify[1] = (uint8_t)scheme;
    verify[2] = (uint8_t)(signatureLength >> 8);
    verify[3] = (uint8_t)signatureLength;
    return OGCoreTLSSendMessage(handshake, OGCoreTLSMessageCertificateVerify, verify, 4 + signatureLength);
}

static int OGCoreTLSModernFlight(OGCoreTLSHandshake *handshake)
{
    OGCoreTLS *tls = handshake->tls;
    const OGCoreTLSSuite *suite = tls->suite;
    size_t hashLength = OGCoreTLSDigestLength(suite);
    uint8_t type, expected[OGCoreTLSHashLimit], hash[OGCoreTLSHashLimit], clientTraffic[OGCoreTLSHashLimit], serverTraffic[OGCoreTLSHashLimit];
    const uint8_t *body;
    size_t length;
    int certified = 0, verified = 0;
    if (!OGCoreTLSExpect(handshake, OGCoreTLSMessageExtensions, &type, &body, &length) || !OGCoreTLSModernExtensions(handshake, body, length)) return 0;
    OGCoreTLSRecordMessage(handshake, type, body, length);
    for (;;) {
        if (!OGCoreTLSExpect(handshake, 0, &type, &body, &length)) return 0;
        if (type == OGCoreTLSMessageCertificateRequest && !certified && !handshake->certificateRequested) {
            if (length < 1 || (size_t)body[0] + 1 > length) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
            if (handshake->options->clientKey &&
                !OGCoreTLSIdentityAccepted(body + 1 + body[0], length - 1 - body[0], OGCoreTLSIdentityScheme(handshake->options->clientKey)))
                return OGCoreTLSFail(handshake, OGCoreTLSStatusIdentity);
            handshake->certificateRequested = 1;
            handshake->requestContextLength = body[0];
            memcpy(handshake->requestContext, body + 1, body[0]);
        } else if ((type == OGCoreTLSMessageCertificate || type == OGCoreTLSMessageCompressedCertificate) && !certified) {
            if (!(type == OGCoreTLSMessageCertificate ? OGCoreTLSModernCertificate(handshake, body, length) : OGCoreTLSInflateCertificate(handshake, body, length))) return 0;
            certified = 1;
        } else if (type == OGCoreTLSMessageCertificateVerify && certified && !verified) {
            if (!OGCoreTLSModernVerify(handshake, body, length)) return 0;
            verified = 1;
        } else if (type == OGCoreTLSMessageFinished && verified) {
            if (length != hashLength || !OGCoreTLSFinishedValue(handshake, handshake->serverSecret, expected) ||
                CRYPTO_memcmp(expected, body, hashLength) != 0) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
            OGCoreTLSRecordMessage(handshake, type, body, length);
            break;
        } else {
            return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
        }
        OGCoreTLSRecordMessage(handshake, type, body, length);
    }
    if (tls->handshake.length != tls->handshakeStart || handshake->transcript.failed) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    if (!OGCoreTLSTranscriptHash(handshake, hash) ||
        !OGCoreTLSExpand(suite, handshake->master, "c ap traffic", hash, hashLength, clientTraffic, hashLength) ||
        !OGCoreTLSExpand(suite, handshake->master, "s ap traffic", hash, hashLength, serverTraffic, hashLength)) return OGCoreTLSFail(handshake, OGCoreTLSStatusMemory);
    if (handshake->plan.sessionIDLength && !handshake->changeSent && !OGCoreTLSSendChange(handshake)) return 0;
    if (!OGCoreTLSDirectionModern(&tls->outgoing, suite, handshake->clientSecret)) return OGCoreTLSFail(handshake, OGCoreTLSStatusMemory);
    if (handshake->settingsAccepted) {
        uint8_t settings[6] = {0, 4, (uint8_t)(handshake->plan.settingsCodepoint >> 8), (uint8_t)handshake->plan.settingsCodepoint, 0, 0};
        if (!OGCoreTLSSendMessage(handshake, OGCoreTLSMessageExtensions, settings, sizeof(settings))) return 0;
    }
    if (handshake->certificateRequested && !OGCoreTLSSendClientIdentity(handshake)) return 0;
    if (!OGCoreTLSFinishedValue(handshake, handshake->clientSecret, expected) ||
        !OGCoreTLSSendMessage(handshake, OGCoreTLSMessageFinished, expected, hashLength)) return OGCoreTLSFail(handshake, OGCoreTLSStatusIO);
    if (!OGCoreTLSDirectionModern(&tls->outgoing, suite, clientTraffic) || !OGCoreTLSDirectionModern(&tls->incoming, suite, serverTraffic))
        return OGCoreTLSFail(handshake, OGCoreTLSStatusMemory);
    OPENSSL_cleanse(clientTraffic, sizeof(clientTraffic));
    OPENSSL_cleanse(serverTraffic, sizeof(serverTraffic));
    return 1;
}

static int OGCoreTLSClassicCertificate(OGCoreTLSHandshake *handshake, const uint8_t *body, size_t length)
{
    const uint8_t *certificates[OGCoreTLSCertificateLimit];
    size_t lengths[OGCoreTLSCertificateLimit], count = 0, offset = 3;
    if (length < 3 || OGCoreTLSRead24(body) != length - 3) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    while (offset < length) {
        size_t size;
        if (offset + 3 > length || count == OGCoreTLSCertificateLimit) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
        size = OGCoreTLSRead24(body + offset);
        offset += 3;
        if (!size || offset + size > length) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
        certificates[count] = body + offset;
        lengths[count++] = size;
        offset += size;
    }
    return OGCoreTLSAcceptChain(handshake, certificates, lengths, count) ? 1 : OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
}

static int OGCoreTLSClassicExchange(OGCoreTLSHandshake *handshake, const uint8_t *body, size_t length)
{
    uint8_t covered[64 + 4 + 255];
    uint16_t group, scheme;
    size_t keyLength, signatureLength;
    if (length < 4 || body[0] != 3) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    group = OGCoreTLSRead16(body + 1);
    keyLength = body[3];
    if (length < 4 + keyLength + 4 || !OGCoreTLSHelloPlanOffersGroup(&handshake->plan, group)) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    scheme = OGCoreTLSRead16(body + 4 + keyLength);
    signatureLength = OGCoreTLSRead16(body + 6 + keyLength);
    if (length != 8 + keyLength + signatureLength || !OGCoreTLSSchemeOffered(handshake, scheme)) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    memcpy(covered, handshake->plan.random, 32);
    memcpy(covered + 32, handshake->serverRandom, 32);
    memcpy(covered + 64, body, 4 + keyLength);
    if (!OGCoreTLSVerifySignature(handshake->peerKey, scheme, 0, covered, 68 + keyLength, body + 8 + keyLength, signatureLength))
        return OGCoreTLSFail(handshake, OGCoreTLSStatusCertificate);
    if (group != OGCoreTLSGroupX25519 && !OGCoreTLSCurveGenerate(handshake, group)) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    if (!OGCoreTLSAgree(handshake, group, body + 4, keyLength)) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    handshake->exchangeGroup = group;
    return 1;
}

static int OGCoreTLSClassicTransport(OGCoreTLSHandshake *handshake, uint8_t *exchange, size_t *exchangeLength)
{
    EVP_PKEY_CTX *context = EVP_PKEY_CTX_new(handshake->peerKey, NULL);
    size_t length = 512;
    int wrapped;
    handshake->shared[0] = 3;
    handshake->shared[1] = 3;
    handshake->sharedLength = 48;
    wrapped = context && EVP_PKEY_get_base_id(handshake->peerKey) == EVP_PKEY_RSA && RAND_bytes(handshake->shared + 2, 46) == 1 &&
        EVP_PKEY_encrypt_init(context) == 1 && EVP_PKEY_CTX_set_rsa_padding(context, RSA_PKCS1_PADDING) == 1 &&
        EVP_PKEY_encrypt(context, exchange + 2, &length, handshake->shared, 48) == 1;
    EVP_PKEY_CTX_free(context);
    if (!wrapped) return 0;
    exchange[0] = (uint8_t)(length >> 8);
    exchange[1] = (uint8_t)length;
    *exchangeLength = 2 + length;
    return 1;
}

static int OGCoreTLSClassicKeys(OGCoreTLSHandshake *handshake)
{
    OGCoreTLS *tls = handshake->tls;
    const OGCoreTLSSuite *suite = tls->suite;
    size_t hashLength = OGCoreTLSDigestLength(suite);
    size_t ivLength = suite->algorithm == OGCoreTLSAlgorithmGCM ? 4 : suite->algorithm == OGCoreTLSAlgorithmChaCha ? 12 : 0;
    size_t blockLength = 2 * (suite->macLength + suite->keyLength + ivLength), offset = 0;
    OGCoreTLSProtection protection = suite->algorithm == OGCoreTLSAlgorithmGCM ? OGCoreTLSProtectionCounter :
        suite->algorithm == OGCoreTLSAlgorithmChaCha ? OGCoreTLSProtectionStream : OGCoreTLSProtectionBlock;
    uint8_t seed[64], block[2 * (32 + 32 + 12)];
    int derived;
    if (handshake->extendedMaster) {
        derived = OGCoreTLSTranscriptHash(handshake, seed) &&
            OGCoreTLSClassicExpand(suite, handshake->shared, handshake->sharedLength, "extended master secret", seed, hashLength, handshake->master, 48);
    } else {
        memcpy(seed, handshake->plan.random, 32);
        memcpy(seed + 32, handshake->serverRandom, 32);
        derived = OGCoreTLSClassicExpand(suite, handshake->shared, handshake->sharedLength, "master secret", seed, 64, handshake->master, 48);
    }
    memcpy(seed, handshake->serverRandom, 32);
    memcpy(seed + 32, handshake->plan.random, 32);
    derived = derived && OGCoreTLSClassicExpand(suite, handshake->master, 48, "key expansion", seed, 64, block, blockLength) &&
        OGCoreTLSDirectionArm(&tls->outgoing, suite, OGCoreTLSProtectionNone) && OGCoreTLSDirectionArm(&tls->incoming, suite, OGCoreTLSProtectionNone);
    OPENSSL_cleanse(handshake->shared, sizeof(handshake->shared));
    if (!derived) return 0;
    memcpy(tls->outgoing.macKey, block + offset, suite->macLength);
    offset += suite->macLength;
    memcpy(tls->incoming.macKey, block + offset, suite->macLength);
    offset += suite->macLength;
    memcpy(tls->outgoing.key, block + offset, suite->keyLength);
    offset += suite->keyLength;
    memcpy(tls->incoming.key, block + offset, suite->keyLength);
    offset += suite->keyLength;
    memcpy(tls->outgoing.iv, block + offset, ivLength);
    offset += ivLength;
    memcpy(tls->incoming.iv, block + offset, ivLength);
    OPENSSL_cleanse(block, sizeof(block));
    handshake->classicProtection = protection;
    return 1;
}

static int OGCoreTLSClassicFinished(OGCoreTLSHandshake *handshake, const char *label, uint8_t out[12])
{
    uint8_t hash[OGCoreTLSHashLimit];
    return OGCoreTLSTranscriptHash(handshake, hash) &&
        OGCoreTLSClassicExpand(handshake->tls->suite, handshake->master, 48, label, hash, OGCoreTLSDigestLength(handshake->tls->suite), out, 12);
}

static int OGCoreTLSClassicFlight(OGCoreTLSHandshake *handshake, const OGCoreTLSServerHello *hello)
{
    static const uint8_t downgrade[7] = {'D', 'O', 'W', 'N', 'G', 'R', 'D'};
    static const uint8_t none[3] = {0, 0, 0};
    OGCoreTLS *tls = handshake->tls;
    const OGCoreTLSSuite *suite = tls->suite;
    uint8_t type, exchange[2 + 512], verify[12];
    const uint8_t *body;
    size_t length, exchangeLength = 0;
    OGCoreTLSProtection protection;
    int exchanged = 0, changed;
    if (OGCoreTLSHelloPlanOffersModern(&handshake->plan) && memcmp(handshake->serverRandom + 24, downgrade, sizeof(downgrade)) == 0 &&
        handshake->serverRandom[31] <= 1) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    handshake->extendedMaster = hello->extendedMaster && OGCoreTLSHelloPlanOffersExtension(&handshake->plan, 23);
    handshake->ticketExpected = hello->ticket;
    OGCoreTLSAcceptName(handshake, hello->name, hello->nameLength);
    if (!OGCoreTLSExpect(handshake, OGCoreTLSMessageCertificate, &type, &body, &length) || !OGCoreTLSClassicCertificate(handshake, body, length)) return 0;
    OGCoreTLSRecordMessage(handshake, type, body, length);
    for (;;) {
        if (!OGCoreTLSExpect(handshake, 0, &type, &body, &length)) return 0;
        if (type == OGCoreTLSMessageStatus && !exchanged) {
        } else if (type == OGCoreTLSMessageKeyExchange && !exchanged && !suite->staticExchange) {
            if (!OGCoreTLSClassicExchange(handshake, body, length)) return 0;
            exchanged = 1;
        } else if (type == OGCoreTLSMessageCertificateRequest && !handshake->certificateRequested) {
            handshake->certificateRequested = 1;
        } else if (type == OGCoreTLSMessageHelloDone && !length && (exchanged || suite->staticExchange)) {
            OGCoreTLSRecordMessage(handshake, type, body, length);
            break;
        } else {
            return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
        }
        OGCoreTLSRecordMessage(handshake, type, body, length);
    }
    if (tls->handshake.length != tls->handshakeStart) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    if (handshake->certificateRequested && !OGCoreTLSSendMessage(handshake, OGCoreTLSMessageCertificate, none, sizeof(none))) return 0;
    if (suite->staticExchange) {
        if (!OGCoreTLSClassicTransport(handshake, exchange, &exchangeLength)) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    } else if (handshake->exchangeGroup == OGCoreTLSGroupX25519) {
        exchange[0] = 32;
        memcpy(exchange + 1, handshake->x25519Public, 32);
        exchangeLength = 33;
    } else {
        exchange[0] = (uint8_t)handshake->curvePublicLength;
        memcpy(exchange + 1, handshake->curvePublic, handshake->curvePublicLength);
        exchangeLength = 1 + handshake->curvePublicLength;
    }
    if (!OGCoreTLSSendMessage(handshake, OGCoreTLSMessageClientKeyExchange, exchange, exchangeLength)) return 0;
    if (!OGCoreTLSClassicKeys(handshake)) return OGCoreTLSFail(handshake, OGCoreTLSStatusMemory);
    protection = handshake->classicProtection;
    if (!OGCoreTLSSendChange(handshake)) return 0;
    tls->outgoing.protection = protection;
    if (!OGCoreTLSClassicFinished(handshake, "client finished", verify) ||
        !OGCoreTLSSendMessage(handshake, OGCoreTLSMessageFinished, verify, sizeof(verify))) return OGCoreTLSFail(handshake, OGCoreTLSStatusIO);
    for (;;) {
        changed = OGCoreTLSNextMessage(handshake, 1, &type, &body, &length);
        if (!changed) return 0;
        if (changed == 2) break;
        if (type != OGCoreTLSMessageTicket || !handshake->ticketExpected) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
        handshake->ticketExpected = 0;
        OGCoreTLSRecordMessage(handshake, type, body, length);
    }
    tls->incoming.protection = protection;
    if (!OGCoreTLSExpect(handshake, OGCoreTLSMessageFinished, &type, &body, &length)) return 0;
    if (length != sizeof(verify) || !OGCoreTLSClassicFinished(handshake, "server finished", verify) ||
        CRYPTO_memcmp(verify, body, sizeof(verify)) != 0 || tls->handshake.length != tls->handshakeStart)
        return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    return 1;
}

static int OGCoreTLSNegotiate(OGCoreTLSHandshake *handshake)
{
    OGCoreTLS *tls = handshake->tls;
    OGCoreTLSServerHello hello;
    uint8_t type;
    const uint8_t *body;
    size_t length;
    int retried = 0;
    if (!OGCoreTLSPrepareKeys(handshake)) return OGCoreTLSFail(handshake, OGCoreTLSStatusMemory);
    if (!OGCoreTLSSendHello(handshake, 0, NULL, 0)) return 0;
    for (;;) {
        const OGCoreTLSSuite *suite;
        if (!OGCoreTLSExpect(handshake, OGCoreTLSMessageServerHello, &type, &body, &length)) return 0;
        if (!OGCoreTLSParseServerHello(handshake, body, length, &hello)) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
        suite = OGCoreTLSFindSuite(hello.cipher);
        if (!suite || !OGCoreTLSHelloPlanOffersCipher(&handshake->plan, hello.cipher) ||
            suite->modern != (hello.version == OGCoreTLSVersionModern) || (tls->suite && tls->suite != suite) ||
            (hello.version != OGCoreTLSVersionModern && hello.version != OGCoreTLSVersionClassic) ||
            (hello.version == OGCoreTLSVersionModern && !OGCoreTLSHelloPlanOffersModern(&handshake->plan)))
            return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
        tls->suite = suite;
        if (!hello.retry) break;
        if (retried || hello.version != OGCoreTLSVersionModern || handshake->options->realityKey ||
            !OGCoreTLSHelloPlanOffersGroup(&handshake->plan, hello.group) || OGCoreTLSHelloPlanOffersShare(&handshake->plan, hello.group) ||
            hello.group == OGCoreTLSGroupHybrid) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
        retried = 1;
        {
            uint8_t digest[OGCoreTLSHashLimit];
            size_t hashLength = OGCoreTLSDigestLength(suite);
            uint8_t *cookie = hello.cookieLength ? malloc(hello.cookieLength) : NULL;
            uint16_t group = hello.group;
            size_t cookieLength = hello.cookieLength;
            int sent;
            if (hello.cookieLength && !cookie) return OGCoreTLSFail(handshake, OGCoreTLSStatusMemory);
            if (cookie) memcpy(cookie, hello.cookie, cookieLength);
            OGCoreTLSTranscriptHash(handshake, digest);
            handshake->transcript.length = 0;
            OGCoreTLSRecordMessage(handshake, 254, digest, hashLength);
            OGCoreTLSRecordMessage(handshake, type, body, length);
            sent = OGCoreTLSSendChange(handshake) && OGCoreTLSSendHello(handshake, group, cookie, cookieLength);
            free(cookie);
            if (!sent) return 0;
        }
    }
    tls->version = hello.version;
    handshake->report->version = hello.version;
    handshake->report->cipher = hello.cipher;
    OGCoreTLSRecordMessage(handshake, type, body, length);
    if (handshake->transcript.failed) return OGCoreTLSFail(handshake, OGCoreTLSStatusMemory);
    if (hello.version == OGCoreTLSVersionClassic) {
        if (handshake->options->realityKey) return OGCoreTLSFail(handshake, OGCoreTLSStatusIdentity);
        return OGCoreTLSClassicFlight(handshake, &hello);
    }
    if (!hello.share || !OGCoreTLSHelloPlanOffersGroup(&handshake->plan, hello.group) ||
        !OGCoreTLSAgree(handshake, hello.group, hello.share, hello.shareLength)) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    if (tls->handshake.length != tls->handshakeStart || !OGCoreTLSModernSecrets(handshake)) return OGCoreTLSFail(handshake, OGCoreTLSStatusProtocol);
    return OGCoreTLSModernFlight(handshake);
}

OGCoreTLSTrust *OGCoreTLSTrustCreate(const char *const *bundles, size_t count)
{
    OGCoreTLSTrust *trust = calloc(1, sizeof(*trust));
    if (!trust || !(trust->store = X509_STORE_new())) {
        free(trust);
        return NULL;
    }
    for (size_t i = 0; i < count; i++) {
        BIO *source = BIO_new_mem_buf(bundles[i], -1);
        X509 *certificate;
        while (source && (certificate = PEM_read_bio_X509(source, NULL, NULL, NULL))) {
            X509_STORE_add_cert(trust->store, certificate);
            X509_free(certificate);
        }
        BIO_free(source);
    }
    ERR_clear_error();
    return trust;
}

void OGCoreTLSTrustDestroy(OGCoreTLSTrust *trust)
{
    if (!trust) return;
    X509_STORE_free(trust->store);
    free(trust);
}

static void OGCoreTLSHandshakeRelease(OGCoreTLSHandshake *handshake)
{
    if (handshake->hybridPrivate) OPENSSL_cleanse(handshake->hybridPrivate, VL_MLKEM_PRIVATE_BYTES);
    free(handshake->hybridPrivate);
    free(handshake->hybridPublic);
    EVP_PKEY_free(handshake->curveKey);
    EVP_PKEY_free(handshake->peerKey);
    X509_free(handshake->leaf);
    OGCoreTLSRelease(&handshake->transcript);
    OPENSSL_cleanse(handshake, sizeof(*handshake));
}

OGCoreTLS *OGCoreTLSConnect(int fd, const OGCoreTLSOptions *options, OGCoreTLSReport *report)
{
    static const char *const browserNames[2] = {"h2", "http/1.1"};
    OGCoreTLSHandshake *handshake = calloc(1, sizeof(*handshake));
    OGCoreTLS *tls = calloc(1, sizeof(*tls));
    OGCoreTLSProfile profile = options->profile;
    int connected = 0;
    memset(report, 0, sizeof(*report));
    report->alert = -1;
    report->verification = X509_V_ERR_UNSPECIFIED;
    if (!handshake || !tls || pthread_mutex_init(&tls->outgoingLock, NULL) != 0) {
        free(handshake);
        free(tls);
        report->status = OGCoreTLSStatusMemory;
        return NULL;
    }
    if ((options->realityKey || options->signHello) && !OGCoreTLSProfileModern(profile)) profile = OGCoreTLSProfileChrome;
    tls->fd = fd;
    tls->alert = -1;
    tls->deadline = OGCoreTLSNow() + (int64_t)(options->timeoutSeconds > 0 ? options->timeoutSeconds : 10) * 1000;
    tls->cancelled = options->cancelled;
    tls->cancelContext = options->cancelContext;
    tls->openRecord = options->openRecord;
    tls->recordContext = options->recordContext;
    handshake->tls = tls;
    handshake->options = options;
    handshake->report = report;
    if (options->nameCount > OGCoreTLSHelloNameLimit || !OGCoreTLSHelloPlanCreate(&handshake->plan, profile)) {
        report->status = OGCoreTLSStatusMemory;
    } else {
        if (options->nameCount) {
            memcpy(handshake->names, options->names, options->nameCount * sizeof(options->names[0]));
            handshake->nameCount = options->nameCount;
        } else if (handshake->plan.offersNames) {
            handshake->names[0] = browserNames[0];
            handshake->names[1] = browserNames[1];
            handshake->nameCount = profile == OGCoreTLSProfile360 ? 0 : 2;
            if (profile == OGCoreTLSProfile360) handshake->names[handshake->nameCount++] = browserNames[1];
        }
        connected = OGCoreTLSNegotiate(handshake);
    }
    OGCoreTLSHandshakeRelease(handshake);
    free(handshake);
    tls->cancelled = NULL;
    tls->cancelContext = NULL;
    tls->deadline = 0;
    tls->handshakeStart = tls->handshake.length = 0;
    if (connected) return tls;
    if (report->status == OGCoreTLSStatusOK) report->status = OGCoreTLSStatusProtocol;
    OGCoreTLSDirectionReset(&tls->incoming);
    OGCoreTLSDirectionReset(&tls->outgoing);
    OGCoreTLSRelease(&tls->handshake);
    pthread_mutex_destroy(&tls->outgoingLock);
    OPENSSL_cleanse(tls, sizeof(*tls));
    free(tls);
    return NULL;
}

static int OGCoreTLSRotate(OGCoreTLSDirection *direction)
{
    uint8_t next[OGCoreTLSHashLimit];
    const OGCoreTLSSuite *suite = direction->suite;
    int rotated = OGCoreTLSExpand(suite, direction->secret, "traffic upd", NULL, 0, next, OGCoreTLSDigestLength(suite)) &&
        OGCoreTLSDirectionModern(direction, suite, next);
    OPENSSL_cleanse(next, sizeof(next));
    return rotated;
}

static int OGCoreTLSPostHandshake(OGCoreTLS *tls, const uint8_t *plain, size_t length)
{
    OGCoreTLSAppend(&tls->handshake, plain, length);
    if (tls->handshake.failed) return 0;
    for (;;) {
        size_t available = tls->handshake.length - tls->handshakeStart, bodyLength;
        const uint8_t *message = tls->handshake.data + tls->handshakeStart;
        if (available < 4) break;
        bodyLength = OGCoreTLSRead24(message + 1);
        if (bodyLength > OGCoreTLSHandshakeLimit) return 0;
        if (available < 4 + bodyLength) break;
        tls->handshakeStart += 4 + bodyLength;
        if (tls->version == OGCoreTLSVersionModern && message[0] == OGCoreTLSMessageKeyUpdate) {
            static const uint8_t acknowledge[5] = {OGCoreTLSMessageKeyUpdate, 0, 0, 1, 0};
            int answered = 1;
            if (bodyLength != 1 || message[4] > 1 || tls->handshakeStart != tls->handshake.length || !OGCoreTLSRotate(&tls->incoming)) return 0;
            if (message[4] == 1) {
                pthread_mutex_lock(&tls->outgoingLock);
                answered = OGCoreTLSSendRecords(tls, OGCoreTLSRecordHandshake, acknowledge, sizeof(acknowledge)) && OGCoreTLSRotate(&tls->outgoing);
                pthread_mutex_unlock(&tls->outgoingLock);
            }
            if (!answered) return 0;
        } else if (tls->version == OGCoreTLSVersionClassic && message[0] == OGCoreTLSMessageHelloRequest) {
            if (!OGCoreTLSSendAlert(tls, 1, 100)) return 0;
        } else if (tls->version != OGCoreTLSVersionModern || message[0] != OGCoreTLSMessageTicket) {
            return 0;
        }
    }
    if (tls->handshakeStart == tls->handshake.length) tls->handshakeStart = tls->handshake.length = 0;
    return 1;
}

static ssize_t OGCoreTLSTakePlain(OGCoreTLS *tls, uint8_t *bytes, size_t capacity)
{
    size_t count = tls->plainEnd - tls->plainStart;
    if (count > capacity) count = capacity;
    memcpy(bytes, tls->plain + tls->plainStart, count);
    tls->plainStart += count;
    return (ssize_t)count;
}

ssize_t OGCoreTLSRead(OGCoreTLS *tls, uint8_t *bytes, size_t capacity)
{
    int filled = 0;
    if (!capacity) return OGCoreStreamAgain;
    for (;;) {
        uint8_t type;
        uint8_t *plain;
        size_t length;
        int taken;
        if (tls->plainEnd > tls->plainStart) return OGCoreTLSTakePlain(tls, bytes, capacity);
        if (tls->closed) return 0;
        if (tls->failed) return -1;
        taken = OGCoreTLSNextRecord(tls, &type, &plain, &length);
        if (taken < 0) {
            tls->failed = 1;
            return -1;
        }
        if (!taken) {
            ssize_t received;
            if (filled) return OGCoreStreamAgain;
            received = OGCoreTLSFill(tls);
            if (received == 0) {
                tls->closed = 1;
                return 0;
            }
            if (received < 0) {
                tls->failed = 1;
                return -1;
            }
            filled = 1;
            continue;
        }
        if (type == OGCoreTLSRecordData) {
            memcpy(tls->plain, plain, length);
            tls->plainStart = 0;
            tls->plainEnd = length;
        } else if (type == OGCoreTLSRecordAlert) {
            tls->alert = length >= 2 ? plain[1] : 0;
            if (length < 2) {
                tls->failed = 1;
                return -1;
            }
            if (plain[1] == 0) {
                tls->closed = 1;
                return 0;
            }
            if (!(plain[0] == 1 && (tls->version == OGCoreTLSVersionClassic || plain[1] == 90))) {
                tls->failed = 1;
                return -1;
            }
        } else if (type == OGCoreTLSRecordHandshake) {
            if (!OGCoreTLSPostHandshake(tls, plain, length)) {
                tls->failed = 1;
                return -1;
            }
        } else if (type != OGCoreTLSRecordChange || tls->version != OGCoreTLSVersionModern) {
            tls->failed = 1;
            return -1;
        }
    }
}

void OGCoreTLSDetach(OGCoreTLS *tls)
{
    tls->detached = 1;
}

ssize_t OGCoreTLSReadDetached(OGCoreTLS *tls, uint8_t *bytes, size_t capacity)
{
    size_t buffered = tls->inputEnd - tls->inputStart;
    ssize_t received;
    tls->detached = 1;
    if (tls->plainEnd > tls->plainStart) return OGCoreTLSTakePlain(tls, bytes, capacity);
    if (buffered) {
        size_t count = buffered < capacity ? buffered : capacity;
        memcpy(bytes, tls->input + tls->inputStart, count);
        tls->inputStart += count;
        return (ssize_t)count;
    }
    do {
        received = recv(tls->fd, bytes, capacity, 0);
    } while (received < 0 && errno == EINTR);
    return received;
}

int OGCoreTLSWrite(OGCoreTLS *tls, const uint8_t *bytes, size_t length)
{
    int written;
    if (!length) return 1;
    pthread_mutex_lock(&tls->outgoingLock);
    written = !tls->failed && OGCoreTLSSendRecords(tls, OGCoreTLSRecordData, bytes, length);
    pthread_mutex_unlock(&tls->outgoingLock);
    return written;
}

int OGCoreTLSPending(const OGCoreTLS *tls)
{
    size_t available = tls->inputEnd - tls->inputStart;
    if (tls->plainEnd > tls->plainStart) return 1;
    if (tls->detached) return available > 0;
    return available >= 5 && available >= 5 + (size_t)OGCoreTLSRead16(tls->input + tls->inputStart + 3);
}

int OGCoreTLSPeerAlert(const OGCoreTLS *tls)
{
    return tls->alert;
}

static void OGCoreTLSDispose(OGCoreTLS *tls)
{
    OGCoreTLSDirectionReset(&tls->incoming);
    OGCoreTLSDirectionReset(&tls->outgoing);
    OGCoreTLSRelease(&tls->handshake);
    pthread_mutex_destroy(&tls->outgoingLock);
    OPENSSL_cleanse(tls, sizeof(*tls));
    free(tls);
}

ssize_t OGCoreTLSAbandon(OGCoreTLS *tls, uint8_t *bytes, size_t capacity)
{
    size_t length = tls->inputEnd - tls->inputStart;
    ssize_t copied = length <= capacity ? (ssize_t)length : -1;
    if (copied > 0) memcpy(bytes, tls->input + tls->inputStart, length);
    OGCoreTLSDispose(tls);
    return copied;
}

void OGCoreTLSClose(OGCoreTLS *tls)
{
    if (!tls) return;
    if (!tls->failed && !tls->closed) {
        struct timeval wait = {1, 0};
        setsockopt(tls->fd, SOL_SOCKET, SO_SNDTIMEO, &wait, sizeof(wait));
        OGCoreTLSSendAlert(tls, 1, 0);
    }
    OGCoreTLSDispose(tls);
}
