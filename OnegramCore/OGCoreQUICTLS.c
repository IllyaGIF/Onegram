#include "OGCoreQUICTLS.h"
#include "OGCoreTLSIdentity.h"
#include "monocypher.h"

#include <arpa/inet.h>
#include <openssl/err.h>
#include <openssl/evp.h>
#include <openssl/hmac.h>
#include <openssl/pem.h>
#include <openssl/rsa.h>
#include <openssl/sha.h>
#include <openssl/x509.h>
#include <openssl/x509v3.h>
#include <stdlib.h>
#include <string.h>

enum {
    OGTLSClientHello = 1,
    OGTLSServerHello = 2,
    OGTLSEncryptedExtensions = 8,
    OGTLSCertificate = 11,
    OGTLSCertificateRequest = 13,
    OGTLSCertificateVerify = 15,
    OGTLSFinished = 20,
    OGTLSNewSessionTicket = 4
};

enum {
    OGTLSStateServerHello = 0,
    OGTLSStateEncryptedExtensions,
    OGTLSStateCertificate,
    OGTLSStateCertificateVerify,
    OGTLSStateFinished,
    OGTLSStateComplete,
    OGTLSStateFailed
};

enum {
    OGTLSCertificateLimit = 8
};

struct OGQUICTLS {
    OGQUICTLSOptions options;
    char *serverName;
    char *alpn;
    char *trustedCertificates;
    uint8_t pin[32];
    int hasPin;
    uint8_t remembered[32];
    int hasRemembered;
    uint8_t peerHash[32];
    int hasPeerHash;
    int certificateChanged;
    uint8_t *transportParameters;
    size_t transportParametersLength;
    uint8_t privateKey[32];
    SHA256_CTX transcript;
    int state;
    int cipher;
    OGQUICBuffer input[OGQUICLevelCount];
    OGQUICBuffer output[OGQUICLevelCount];
    int secretsReady[OGQUICLevelCount];
    uint8_t clientSecrets[OGQUICLevelCount][32];
    uint8_t serverSecrets[OGQUICLevelCount][32];
    uint8_t handshakeSecret[32];
    uint8_t exporterSecret[32];
    uint8_t *peerParameters;
    size_t peerParametersLength;
    uint8_t *certificates[OGTLSCertificateLimit];
    size_t certificateLengths[OGTLSCertificateLimit];
    size_t certificateCount;
    EVP_PKEY *curveKey;
    uint8_t curvePublic[65];
    EVP_PKEY *clientKey;
    uint8_t *clientCertificate;
    size_t clientCertificateLength;
    uint8_t *peerPublicKey;
    size_t peerPublicKeyLength;
    int certificateRequested;
    uint8_t requestContext[255];
    size_t requestContextLength;
    const char *error;
};

int OGQUICBufferAppend(OGQUICBuffer *buffer, const uint8_t *bytes, size_t length)
{
    if (!length) return 1;
    if (buffer->length + length > buffer->capacity) {
        size_t capacity = buffer->capacity ? buffer->capacity : 1024;
        uint8_t *data;
        while (capacity < buffer->length + length) capacity *= 2;
        data = realloc(buffer->data, capacity);
        if (!data) return 0;
        buffer->data = data;
        buffer->capacity = capacity;
    }
    memcpy(buffer->data + buffer->length, bytes, length);
    buffer->length += length;
    return 1;
}

void OGQUICBufferConsume(OGQUICBuffer *buffer, size_t length)
{
    if (length >= buffer->length) {
        buffer->length = 0;
        return;
    }
    memmove(buffer->data, buffer->data + length, buffer->length - length);
    buffer->length -= length;
}

void OGQUICBufferFree(OGQUICBuffer *buffer)
{
    free(buffer->data);
    memset(buffer, 0, sizeof(*buffer));
}

void OGQUICHKDFExtract(const uint8_t *salt, size_t saltLength, const uint8_t *secret, size_t secretLength, uint8_t out[32])
{
    static const uint8_t zero[32];
    unsigned int written = 32;
    HMAC(EVP_sha256(), saltLength ? salt : zero, saltLength ? (int)saltLength : 32, secretLength ? secret : zero, secretLength ? secretLength : 32, out, &written);
}

static void OGTLSExpandLabel(const uint8_t secret[32], const uint8_t *label, size_t labelLength, const uint8_t *context, size_t contextLength, uint8_t *out, size_t length)
{
    uint8_t info[2 + 1 + 255 + 1 + 255 + 1], block[32];
    size_t infoLength = 0, produced = 0;
    uint8_t counter = 1;
    info[infoLength++] = (uint8_t)(length >> 8);
    info[infoLength++] = (uint8_t)length;
    info[infoLength++] = (uint8_t)(6 + labelLength);
    memcpy(info + infoLength, "tls13 ", 6);
    infoLength += 6;
    memcpy(info + infoLength, label, labelLength);
    infoLength += labelLength;
    info[infoLength++] = (uint8_t)contextLength;
    if (contextLength) memcpy(info + infoLength, context, contextLength);
    infoLength += contextLength;
    while (produced < length) {
        uint8_t input[32 + sizeof(info) + 1];
        size_t inputLength = 0;
        unsigned int written = 32;
        size_t chunk;
        if (counter > 1) {
            memcpy(input, block, 32);
            inputLength = 32;
        }
        memcpy(input + inputLength, info, infoLength);
        inputLength += infoLength;
        input[inputLength++] = counter;
        HMAC(EVP_sha256(), secret, 32, input, inputLength, block, &written);
        chunk = length - produced < 32 ? length - produced : 32;
        memcpy(out + produced, block, chunk);
        produced += chunk;
        counter++;
    }
}

void OGQUICHKDFExpandLabel(const uint8_t secret[32], const char *label, const uint8_t *context, size_t contextLength, uint8_t *out, size_t length)
{
    OGTLSExpandLabel(secret, (const uint8_t *)label, strlen(label), context, contextLength, out, length);
}

static void OGTLSDeriveSecret(const uint8_t secret[32], const char *label, const uint8_t hash[32], uint8_t out[32])
{
    OGQUICHKDFExpandLabel(secret, label, hash, 32, out, 32);
}

static void OGTLSTranscriptHash(const OGQUICTLS *tls, uint8_t out[32])
{
    SHA256_CTX copy = tls->transcript;
    SHA256_Final(out, &copy);
}

static char *OGTLSCopyString(const char *text)
{
    size_t length;
    char *copy;
    if (!text) return NULL;
    length = strlen(text);
    copy = malloc(length + 1);
    if (copy) memcpy(copy, text, length + 1);
    return copy;
}

static uint8_t *OGTLSCopyBytes(const uint8_t *bytes, size_t length)
{
    uint8_t *copy = bytes && length ? malloc(length) : NULL;
    if (copy) memcpy(copy, bytes, length);
    return copy;
}

OGQUICTLS *OGQUICTLSCreate(const OGQUICTLSOptions *options)
{
    OGQUICTLS *tls = calloc(1, sizeof(*tls));
    if (!tls) return NULL;
    tls->options = *options;
    tls->serverName = OGTLSCopyString(options->serverName);
    tls->alpn = OGTLSCopyString(options->alpn);
    tls->trustedCertificates = OGTLSCopyString(options->trustedCertificates);
    if (options->pinnedCertificateHash) {
        memcpy(tls->pin, options->pinnedCertificateHash, 32);
        tls->hasPin = 1;
    }
    if (options->rememberedCertificateHash) {
        memcpy(tls->remembered, options->rememberedCertificateHash, 32);
        tls->hasRemembered = 1;
    }
    if (options->transportParametersLength) {
        tls->transportParameters = malloc(options->transportParametersLength);
        if (tls->transportParameters) {
            memcpy(tls->transportParameters, options->transportParameters, options->transportParametersLength);
            tls->transportParametersLength = options->transportParametersLength;
        }
    }
    if (options->clientKey && options->clientCertificateLength) {
        tls->clientCertificate = OGTLSCopyBytes(options->clientCertificate, options->clientCertificateLength);
        tls->clientCertificateLength = options->clientCertificateLength;
        tls->clientKey = options->clientKey;
        OGCoreTLSIdentityRetainKey(tls->clientKey);
    }
    if (options->peerPublicKeyLength) {
        tls->peerPublicKey = OGTLSCopyBytes(options->peerPublicKey, options->peerPublicKeyLength);
        tls->peerPublicKeyLength = options->peerPublicKeyLength;
    }
    tls->options.clientKey = NULL;
    tls->options.clientCertificate = NULL;
    tls->options.peerPublicKey = NULL;
    if (!tls->serverName || !tls->alpn || (options->transportParametersLength && !tls->transportParameters) ||
        (tls->clientKey && !tls->clientCertificate) || (options->peerPublicKeyLength && !tls->peerPublicKey)) {
        OGQUICTLSDestroy(tls);
        return NULL;
    }
    SHA256_Init(&tls->transcript);
    return tls;
}

void OGQUICTLSDestroy(OGQUICTLS *tls)
{
    if (!tls) return;
    for (int i = 0; i < OGQUICLevelCount; i++) {
        OGQUICBufferFree(&tls->input[i]);
        OGQUICBufferFree(&tls->output[i]);
    }
    for (size_t i = 0; i < tls->certificateCount; i++) free(tls->certificates[i]);
    free(tls->serverName);
    free(tls->alpn);
    free(tls->trustedCertificates);
    free(tls->transportParameters);
    free(tls->peerParameters);
    free(tls->clientCertificate);
    free(tls->peerPublicKey);
    EVP_PKEY_free(tls->curveKey);
    OGCoreTLSIdentityReleaseKey(tls->clientKey);
    crypto_wipe(tls, sizeof(*tls));
    free(tls);
}

static void OGTLSRandom(uint8_t *bytes, size_t length)
{
    while (length) {
        uint32_t value = arc4random();
        size_t chunk = length < 4 ? length : 4;
        memcpy(bytes, &value, chunk);
        bytes += chunk;
        length -= chunk;
    }
}

static int OGTLSPut16(OGQUICBuffer *buffer, size_t value)
{
    uint8_t bytes[2] = {(uint8_t)(value >> 8), (uint8_t)value};
    return OGQUICBufferAppend(buffer, bytes, 2);
}

static int OGTLSGenerateCurveShare(OGQUICTLS *tls)
{
    unsigned char *encoded = NULL;
    size_t length;
    EVP_PKEY_free(tls->curveKey);
    tls->curveKey = EVP_PKEY_Q_keygen(NULL, NULL, "EC", "P-256");
    if (!tls->curveKey) {
        ERR_clear_error();
        return 0;
    }
    length = EVP_PKEY_get1_encoded_public_key(tls->curveKey, &encoded);
    if (length != sizeof(tls->curvePublic)) {
        OPENSSL_free(encoded);
        EVP_PKEY_free(tls->curveKey);
        tls->curveKey = NULL;
        ERR_clear_error();
        return 0;
    }
    memcpy(tls->curvePublic, encoded, length);
    OPENSSL_free(encoded);
    return 1;
}

static int OGTLSCurveAgree(OGQUICTLS *tls, const uint8_t *peer, size_t peerLength, uint8_t shared[32])
{
    EVP_PKEY *peerKey = EVP_PKEY_new();
    EVP_PKEY_CTX *context = NULL;
    size_t length = 32;
    int agreed = peerKey && EVP_PKEY_copy_parameters(peerKey, tls->curveKey) == 1 &&
        EVP_PKEY_set1_encoded_public_key(peerKey, peer, peerLength) == 1 &&
        (context = EVP_PKEY_CTX_new(tls->curveKey, NULL)) && EVP_PKEY_derive_init(context) == 1 &&
        EVP_PKEY_derive_set_peer(context, peerKey) == 1 && EVP_PKEY_derive(context, shared, &length) == 1 && length == 32;
    EVP_PKEY_CTX_free(context);
    EVP_PKEY_free(peerKey);
    ERR_clear_error();
    return agreed;
}

static void OGTLSPatch16(OGQUICBuffer *buffer, size_t position)
{
    size_t value = buffer->length - position - 2;
    buffer->data[position] = (uint8_t)(value >> 8);
    buffer->data[position + 1] = (uint8_t)value;
}

static void OGTLSPatch24(OGQUICBuffer *buffer, size_t position)
{
    size_t value = buffer->length - position - 3;
    buffer->data[position] = (uint8_t)(value >> 16);
    buffer->data[position + 1] = (uint8_t)(value >> 8);
    buffer->data[position + 2] = (uint8_t)value;
}

static size_t OGTLSEncodeProtocols(const char *protocols, uint8_t *out, size_t capacity)
{
    size_t length = 0;
    while (*protocols) {
        size_t size = strcspn(protocols, ",");
        if (size) {
            if (size > 255 || length + 1 + size > capacity) return 0;
            out[length++] = (uint8_t)size;
            memcpy(out + length, protocols, size);
            length += size;
        }
        protocols += size;
        if (*protocols) protocols++;
    }
    return length;
}

static int OGTLSOffersProtocol(const char *protocols, const uint8_t *name, size_t length)
{
    while (*protocols) {
        size_t size = strcspn(protocols, ",");
        if (size && size == length && !memcmp(protocols, name, length)) return 1;
        protocols += size;
        if (*protocols) protocols++;
    }
    return 0;
}

int OGQUICTLSStart(OGQUICTLS *tls)
{
    static const uint8_t prefix[] = {OGTLSClientHello, 0, 0, 0, 3, 3};
    static const uint8_t ciphers[] = {0, 4, 0x13, 0x01, 0x13, 0x03, 1, 0};
    static const uint8_t groups[] = {0, 10, 0, 4, 0, 2, 0, 0x1d};
    static const uint8_t curveGroups[] = {0, 10, 0, 6, 0, 4, 0, 0x1d, 0, 0x17};
    static const uint8_t signatures[] = {0, 13, 0, 18, 0, 16, 4, 3, 8, 4, 4, 1, 5, 3, 8, 5, 5, 1, 8, 6, 6, 1};
    static const uint8_t versions[] = {0, 43, 0, 3, 2, 3, 4};
    OGQUICBuffer hello = {0};
    uint8_t random[32], publicKey[32], address[16], protocols[512];
    size_t extensions;
    size_t serverNameLength = strlen(tls->serverName), protocolsLength = OGTLSEncodeProtocols(tls->alpn, protocols, sizeof(protocols));
    int ok, curve;
    if (!protocolsLength || serverNameLength > 255) return 0;
    if (tls->options.offerSecp256r1 && !OGTLSGenerateCurveShare(tls)) return 0;
    curve = tls->curveKey != NULL;
    OGTLSRandom(random, sizeof(random));
    OGTLSRandom(tls->privateKey, sizeof(tls->privateKey));
    crypto_x25519_public_key(publicKey, tls->privateKey);
    ok = OGQUICBufferAppend(&hello, prefix, sizeof(prefix)) && OGQUICBufferAppend(&hello, random, sizeof(random));
    ok = ok && OGQUICBufferAppend(&hello, (const uint8_t *)"\0", 1) && OGQUICBufferAppend(&hello, ciphers, sizeof(ciphers));
    extensions = hello.length;
    ok = ok && OGTLSPut16(&hello, 0);
    if (ok && serverNameLength && !tls->options.omitServerName && inet_pton(AF_INET, tls->serverName, address) != 1 && inet_pton(AF_INET6, tls->serverName, address) != 1) {
        ok = OGTLSPut16(&hello, 0) && OGTLSPut16(&hello, serverNameLength + 5) && OGTLSPut16(&hello, serverNameLength + 3) &&
            OGQUICBufferAppend(&hello, (const uint8_t *)"\0", 1) && OGTLSPut16(&hello, serverNameLength) &&
            OGQUICBufferAppend(&hello, (const uint8_t *)tls->serverName, serverNameLength);
    }
    ok = ok && (curve ? OGQUICBufferAppend(&hello, curveGroups, sizeof(curveGroups)) : OGQUICBufferAppend(&hello, groups, sizeof(groups))) &&
        OGQUICBufferAppend(&hello, signatures, sizeof(signatures)) && OGQUICBufferAppend(&hello, versions, sizeof(versions));
    ok = ok && OGTLSPut16(&hello, 51) && OGTLSPut16(&hello, curve ? 38 + 4 + sizeof(tls->curvePublic) : 38) &&
        OGTLSPut16(&hello, curve ? 36 + 4 + sizeof(tls->curvePublic) : 36) && OGTLSPut16(&hello, 0x1d) &&
        OGTLSPut16(&hello, 32) && OGQUICBufferAppend(&hello, publicKey, 32);
    if (ok && curve)
        ok = OGTLSPut16(&hello, 0x17) && OGTLSPut16(&hello, sizeof(tls->curvePublic)) &&
            OGQUICBufferAppend(&hello, tls->curvePublic, sizeof(tls->curvePublic));
    ok = ok && OGTLSPut16(&hello, 16) && OGTLSPut16(&hello, protocolsLength + 2) && OGTLSPut16(&hello, protocolsLength) &&
        OGQUICBufferAppend(&hello, protocols, protocolsLength);
    ok = ok && OGTLSPut16(&hello, 57) && OGTLSPut16(&hello, tls->transportParametersLength) &&
        OGQUICBufferAppend(&hello, tls->transportParameters, tls->transportParametersLength);
    if (!ok) {
        OGQUICBufferFree(&hello);
        return 0;
    }
    OGTLSPatch16(&hello, extensions);
    OGTLSPatch24(&hello, 1);
    SHA256_Update(&tls->transcript, hello.data, hello.length);
    ok = OGQUICBufferAppend(&tls->output[OGQUICLevelInitial], hello.data, hello.length);
    OGQUICBufferFree(&hello);
    return ok;
}

static int OGTLSFail(OGQUICTLS *tls, const char *error)
{
    tls->state = OGTLSStateFailed;
    tls->error = error;
    return 0;
}

static uint16_t OGTLSRead16(const uint8_t *bytes)
{
    return (uint16_t)((bytes[0] << 8) | bytes[1]);
}

static uint32_t OGTLSRead24(const uint8_t *bytes)
{
    return ((uint32_t)bytes[0] << 16) | ((uint32_t)bytes[1] << 8) | bytes[2];
}

static int OGTLSHandleServerHello(OGQUICTLS *tls, const uint8_t *body, size_t length)
{
    static const uint8_t retryRandom[32] = {
        0xcf, 0x21, 0xad, 0x74, 0xe5, 0x9a, 0x61, 0x11, 0xbe, 0x1d, 0x8c, 0x02, 0x1e, 0x65, 0xb8, 0x91,
        0xc2, 0xa2, 0x11, 0x16, 0x7a, 0xbb, 0x8c, 0x5e, 0x07, 0x9e, 0x09, 0xe2, 0xc8, 0xa8, 0x33, 0x9c
    };
    size_t offset = 0, sessionLength, extensionsEnd;
    int version = 0, haveKey = 0;
    uint8_t shared[32], early[32], derived[32], hash[32], empty[32];
    if (length < 2 + 32 + 1) return OGTLSFail(tls, "short ServerHello");
    if (!memcmp(body + 2, retryRandom, 32)) return OGTLSFail(tls, "server requested HelloRetryRequest");
    offset = 2 + 32;
    sessionLength = body[offset++];
    if (offset + sessionLength + 2 + 1 + 2 > length) return OGTLSFail(tls, "bad ServerHello");
    offset += sessionLength;
    tls->cipher = OGTLSRead16(body + offset);
    offset += 2;
    if (tls->cipher != OGQUICCipherAES128GCM && tls->cipher != OGQUICCipherChaCha20Poly1305) return OGTLSFail(tls, "unsupported cipher suite");
    offset += 1;
    extensionsEnd = offset + 2 + OGTLSRead16(body + offset);
    offset += 2;
    if (extensionsEnd > length) return OGTLSFail(tls, "bad ServerHello extensions");
    while (offset + 4 <= extensionsEnd) {
        uint16_t type = OGTLSRead16(body + offset), size = OGTLSRead16(body + offset + 2);
        const uint8_t *data = body + offset + 4;
        if (offset + 4 + size > extensionsEnd) return OGTLSFail(tls, "bad extension");
        if (type == 43 && size == 2) version = OGTLSRead16(data);
        if (type == 51 && size == 36 && OGTLSRead16(data) == 0x1d && OGTLSRead16(data + 2) == 32) {
            crypto_x25519(shared, tls->privateKey, data + 4);
            haveKey = 1;
        }
        if (type == 51 && tls->curveKey && size == 4 + sizeof(tls->curvePublic) && OGTLSRead16(data) == 0x17 &&
            OGTLSRead16(data + 2) == sizeof(tls->curvePublic)) {
            if (!OGTLSCurveAgree(tls, data + 4, sizeof(tls->curvePublic), shared)) return OGTLSFail(tls, "bad P-256 key share");
            haveKey = 1;
        }
        offset += 4 + size;
    }
    EVP_PKEY_free(tls->curveKey);
    tls->curveKey = NULL;
    if (version != 0x0304 || !haveKey) return OGTLSFail(tls, "server did not negotiate TLS 1.3 with a supported key exchange");
    OGQUICHKDFExtract(NULL, 0, NULL, 0, early);
    SHA256((const unsigned char *)"", 0, empty);
    OGTLSDeriveSecret(early, "derived", empty, derived);
    OGQUICHKDFExtract(derived, 32, shared, 32, tls->handshakeSecret);
    OGTLSTranscriptHash(tls, hash);
    OGTLSDeriveSecret(tls->handshakeSecret, "c hs traffic", hash, tls->clientSecrets[OGQUICLevelHandshake]);
    OGTLSDeriveSecret(tls->handshakeSecret, "s hs traffic", hash, tls->serverSecrets[OGQUICLevelHandshake]);
    tls->secretsReady[OGQUICLevelHandshake] = 1;
    crypto_wipe(shared, sizeof(shared));
    crypto_wipe(tls->privateKey, sizeof(tls->privateKey));
    tls->state = OGTLSStateEncryptedExtensions;
    return 1;
}

static int OGTLSHandleEncryptedExtensions(OGQUICTLS *tls, const uint8_t *body, size_t length)
{
    size_t offset = 2, end;
    int alpnMatched = 0;
    if (length < 2) return OGTLSFail(tls, "bad EncryptedExtensions");
    end = 2 + OGTLSRead16(body);
    if (end > length) return OGTLSFail(tls, "bad EncryptedExtensions");
    while (offset + 4 <= end) {
        uint16_t type = OGTLSRead16(body + offset), size = OGTLSRead16(body + offset + 2);
        const uint8_t *data = body + offset + 4;
        if (offset + 4 + size > end) return OGTLSFail(tls, "bad extension");
        if (type == 16 && size >= 3) {
            size_t protocolLength = data[2];
            alpnMatched = protocolLength + 3 <= size && OGTLSOffersProtocol(tls->alpn, data + 3, protocolLength);
        }
        if (type == 57) {
            free(tls->peerParameters);
            tls->peerParameters = malloc(size ? size : 1);
            if (!tls->peerParameters) return OGTLSFail(tls, "out of memory");
            memcpy(tls->peerParameters, data, size);
            tls->peerParametersLength = size;
        }
        offset += 4 + size;
    }
    if (!alpnMatched) return OGTLSFail(tls, "server did not accept ALPN");
    if (!tls->peerParameters) return OGTLSFail(tls, "server sent no QUIC transport parameters");
    tls->state = OGTLSStateCertificate;
    return 1;
}

static int OGTLSHandleCertificateRequest(OGQUICTLS *tls, const uint8_t *body, size_t length)
{
    size_t contextLength;
    if (!tls->clientKey) return OGTLSFail(tls, "server requires a client certificate");
    if (tls->certificateRequested || length < 1) return OGTLSFail(tls, "bad CertificateRequest");
    contextLength = body[0];
    if (1 + contextLength > length) return OGTLSFail(tls, "bad CertificateRequest");
    if (!OGCoreTLSIdentityAccepted(body + 1 + contextLength, length - 1 - contextLength, OGCoreTLSIdentityScheme(tls->clientKey)))
        return OGTLSFail(tls, "server does not accept the client key");
    memcpy(tls->requestContext, body + 1, contextLength);
    tls->requestContextLength = contextLength;
    tls->certificateRequested = 1;
    return 1;
}

static int OGTLSHandleCertificate(OGQUICTLS *tls, const uint8_t *body, size_t length)
{
    size_t offset, end;
    if (length < 4) return OGTLSFail(tls, "bad Certificate");
    offset = 1 + body[0];
    if (offset + 3 > length) return OGTLSFail(tls, "bad Certificate");
    end = offset + 3 + OGTLSRead24(body + offset);
    offset += 3;
    if (end > length) return OGTLSFail(tls, "bad Certificate");
    while (offset + 3 <= end) {
        size_t size = OGTLSRead24(body + offset);
        if (offset + 3 + size + 2 > end) return OGTLSFail(tls, "bad certificate entry");
        if (tls->certificateCount < OGTLSCertificateLimit) {
            tls->certificates[tls->certificateCount] = malloc(size ? size : 1);
            if (!tls->certificates[tls->certificateCount]) return OGTLSFail(tls, "out of memory");
            memcpy(tls->certificates[tls->certificateCount], body + offset + 3, size);
            tls->certificateLengths[tls->certificateCount++] = size;
        }
        offset += 3 + size;
        offset += 2 + OGTLSRead16(body + offset);
    }
    if (!tls->certificateCount) return OGTLSFail(tls, "server sent no certificate");
    tls->state = OGTLSStateCertificateVerify;
    return 1;
}

static X509_STORE *OGTLSCreateStore(const char *bundle)
{
    X509_STORE *store = X509_STORE_new();
    BIO *certificates;
    X509 *certificate;
    if (!store || !bundle) return store;
    certificates = BIO_new_mem_buf((void *)bundle, -1);
    while (certificates && (certificate = PEM_read_bio_X509(certificates, NULL, NULL, NULL))) {
        X509_STORE_add_cert(store, certificate);
        X509_free(certificate);
    }
    BIO_free(certificates);
    ERR_clear_error();
    return store;
}

static int OGTLSVerifyChain(OGQUICTLS *tls, X509 *leaf)
{
    X509_STORE *store = OGTLSCreateStore(tls->trustedCertificates);
    STACK_OF(X509) *chain = sk_X509_new_null();
    X509_STORE_CTX *context = X509_STORE_CTX_new();
    uint8_t address[16];
    int valid = 0;
    if (store && chain && context) {
        for (size_t i = 1; i < tls->certificateCount; i++) {
            const unsigned char *cursor = tls->certificates[i];
            X509 *intermediate = d2i_X509(NULL, &cursor, (long)tls->certificateLengths[i]);
            if (intermediate) sk_X509_push(chain, intermediate);
        }
        if (X509_STORE_CTX_init(context, store, leaf, chain) == 1 && X509_verify_cert(context) == 1) {
            if (inet_pton(AF_INET, tls->serverName, address) == 1 || inet_pton(AF_INET6, tls->serverName, address) == 1)
                valid = X509_check_ip_asc(leaf, tls->serverName, 0) == 1;
            else
                valid = X509_check_host(leaf, tls->serverName, strlen(tls->serverName), X509_CHECK_FLAG_NO_PARTIAL_WILDCARDS, NULL) == 1;
        }
    }
    if (context) X509_STORE_CTX_free(context);
    if (chain) sk_X509_pop_free(chain, X509_free);
    if (store) X509_STORE_free(store);
    ERR_clear_error();
    return valid;
}

static int OGTLSHandleCertificateVerify(OGQUICTLS *tls, const uint8_t *body, size_t length, const uint8_t transcript[32])
{
    static const char context[] = "TLS 1.3, server CertificateVerify";
    uint8_t content[64 + sizeof(context) + 32];
    const unsigned char *cursor = tls->certificates[0];
    X509 *leaf;
    EVP_PKEY *key;
    EVP_MD_CTX *digest;
    EVP_PKEY_CTX *keyContext = NULL;
    const EVP_MD *hash;
    uint16_t algorithm;
    size_t signatureLength;
    int verified = 0, pss;
    if (length < 4) return OGTLSFail(tls, "bad CertificateVerify");
    algorithm = OGTLSRead16(body);
    signatureLength = OGTLSRead16(body + 2);
    if (4 + signatureLength > length) return OGTLSFail(tls, "bad CertificateVerify");
    SHA256(tls->certificates[0], tls->certificateLengths[0], tls->peerHash);
    tls->hasPeerHash = 1;
    if (tls->hasPin && memcmp(tls->peerHash, tls->pin, 32) != 0) return OGTLSFail(tls, "certificate does not match pinned SHA-256");
    leaf = d2i_X509(NULL, &cursor, (long)tls->certificateLengths[0]);
    if (!leaf) return OGTLSFail(tls, "bad server certificate");
    if (tls->peerPublicKey && !OGCoreTLSIdentityMatches(X509_get0_pubkey(leaf), tls->peerPublicKey, tls->peerPublicKeyLength)) {
        X509_free(leaf);
        return OGTLSFail(tls, "server key does not match the pinned key");
    }
    if (!tls->peerPublicKey && !tls->hasPin && !tls->options.insecure && !OGTLSVerifyChain(tls, leaf)) {
        X509_free(leaf);
        return OGTLSFail(tls, "server certificate is not trusted");
    }
    if (!tls->peerPublicKey && !tls->hasPin && tls->options.insecure && tls->hasRemembered && memcmp(tls->peerHash, tls->remembered, 32) != 0 && !OGTLSVerifyChain(tls, leaf)) {
        X509_free(leaf);
        tls->certificateChanged = 1;
        return OGTLSFail(tls, "server certificate changed");
    }
    switch (algorithm) {
        case 0x0403: case 0x0804: hash = EVP_sha256(); break;
        case 0x0503: case 0x0805: hash = EVP_sha384(); break;
        case 0x0806: hash = EVP_sha512(); break;
        default:
            X509_free(leaf);
            return OGTLSFail(tls, "unsupported signature algorithm");
    }
    pss = algorithm >= 0x0804 && algorithm <= 0x0806;
    memset(content, 0x20, 64);
    memcpy(content + 64, context, sizeof(context));
    memcpy(content + 64 + sizeof(context), transcript, 32);
    key = X509_get_pubkey(leaf);
    digest = EVP_MD_CTX_new();
    if (key && digest && EVP_DigestVerifyInit(digest, &keyContext, hash, NULL, key) == 1 &&
        (!pss || (EVP_PKEY_CTX_set_rsa_padding(keyContext, RSA_PKCS1_PSS_PADDING) == 1 && EVP_PKEY_CTX_set_rsa_pss_saltlen(keyContext, -1) == 1)) &&
        EVP_DigestVerifyUpdate(digest, content, sizeof(content)) == 1)
        verified = EVP_DigestVerifyFinal(digest, (unsigned char *)body + 4, signatureLength) == 1;
    if (digest) EVP_MD_CTX_free(digest);
    if (key) EVP_PKEY_free(key);
    X509_free(leaf);
    ERR_clear_error();
    if (!verified) return OGTLSFail(tls, "bad server signature");
    tls->state = OGTLSStateFinished;
    return 1;
}

static void OGTLSFinishedMAC(const uint8_t secret[32], const uint8_t transcript[32], uint8_t out[32])
{
    uint8_t key[32];
    unsigned int written = 32;
    OGQUICHKDFExpandLabel(secret, "finished", NULL, 0, key, 32);
    HMAC(EVP_sha256(), key, 32, transcript, 32, out, &written);
}

static int OGTLSAppendHandshake(OGQUICTLS *tls, uint8_t type, const uint8_t *body, size_t length)
{
    uint8_t header[4] = {type, (uint8_t)(length >> 16), (uint8_t)(length >> 8), (uint8_t)length};
    SHA256_Update(&tls->transcript, header, sizeof(header));
    SHA256_Update(&tls->transcript, body, length);
    return OGQUICBufferAppend(&tls->output[OGQUICLevelHandshake], header, sizeof(header)) &&
        OGQUICBufferAppend(&tls->output[OGQUICLevelHandshake], body, length);
}

static int OGTLSSendClientIdentity(OGQUICTLS *tls)
{
    OGQUICBuffer certificate = {0};
    uint8_t hash[32], verify[4 + OGCoreTLSIdentitySignatureLimit];
    uint16_t scheme = OGCoreTLSIdentityScheme(tls->clientKey);
    size_t certificateLength = tls->clientCertificateLength, listLength = 3 + certificateLength + 2, signatureLength = 0;
    uint8_t contextLength = (uint8_t)tls->requestContextLength;
    uint8_t list[3] = {(uint8_t)(listLength >> 16), (uint8_t)(listLength >> 8), (uint8_t)listLength};
    uint8_t entry[3] = {(uint8_t)(certificateLength >> 16), (uint8_t)(certificateLength >> 8), (uint8_t)certificateLength};
    uint8_t extensions[2] = {0, 0};
    int ok = OGQUICBufferAppend(&certificate, &contextLength, 1) &&
        OGQUICBufferAppend(&certificate, tls->requestContext, tls->requestContextLength) &&
        OGQUICBufferAppend(&certificate, list, sizeof(list)) && OGQUICBufferAppend(&certificate, entry, sizeof(entry)) &&
        OGQUICBufferAppend(&certificate, tls->clientCertificate, certificateLength) &&
        OGQUICBufferAppend(&certificate, extensions, sizeof(extensions)) &&
        OGTLSAppendHandshake(tls, OGTLSCertificate, certificate.data, certificate.length);
    OGQUICBufferFree(&certificate);
    if (!ok) return OGTLSFail(tls, "out of memory");
    OGTLSTranscriptHash(tls, hash);
    if (!OGCoreTLSIdentitySign(tls->clientKey, scheme, hash, sizeof(hash), verify + 4, OGCoreTLSIdentitySignatureLimit, &signatureLength))
        return OGTLSFail(tls, "unable to sign the client certificate proof");
    verify[0] = (uint8_t)(scheme >> 8);
    verify[1] = (uint8_t)scheme;
    verify[2] = (uint8_t)(signatureLength >> 8);
    verify[3] = (uint8_t)signatureLength;
    if (!OGTLSAppendHandshake(tls, OGTLSCertificateVerify, verify, 4 + signatureLength)) return OGTLSFail(tls, "out of memory");
    return 1;
}

static int OGTLSHandleFinished(OGQUICTLS *tls, const uint8_t *body, size_t length, const uint8_t transcript[32])
{
    uint8_t expected[32], derived[32], master[32], hash[32], empty[32], finished[4 + 32];
    OGTLSFinishedMAC(tls->serverSecrets[OGQUICLevelHandshake], transcript, expected);
    if (length != 32 || crypto_verify32(expected, body) != 0) return OGTLSFail(tls, "bad server Finished");
    OGTLSTranscriptHash(tls, hash);
    SHA256((const unsigned char *)"", 0, empty);
    OGTLSDeriveSecret(tls->handshakeSecret, "derived", empty, derived);
    OGQUICHKDFExtract(derived, 32, NULL, 0, master);
    OGTLSDeriveSecret(master, "c ap traffic", hash, tls->clientSecrets[OGQUICLevelApplication]);
    OGTLSDeriveSecret(master, "s ap traffic", hash, tls->serverSecrets[OGQUICLevelApplication]);
    OGTLSDeriveSecret(master, "exp master", hash, tls->exporterSecret);
    if (tls->certificateRequested) {
        if (!OGTLSSendClientIdentity(tls)) {
            crypto_wipe(master, sizeof(master));
            return 0;
        }
        OGTLSTranscriptHash(tls, hash);
    }
    finished[0] = OGTLSFinished;
    finished[1] = 0;
    finished[2] = 0;
    finished[3] = 32;
    OGTLSFinishedMAC(tls->clientSecrets[OGQUICLevelHandshake], hash, finished + 4);
    SHA256_Update(&tls->transcript, finished, sizeof(finished));
    if (!OGQUICBufferAppend(&tls->output[OGQUICLevelHandshake], finished, sizeof(finished))) return OGTLSFail(tls, "out of memory");
    tls->secretsReady[OGQUICLevelApplication] = 1;
    crypto_wipe(master, sizeof(master));
    tls->state = OGTLSStateComplete;
    return 1;
}

int OGQUICTLSReceive(OGQUICTLS *tls, int level, const uint8_t *bytes, size_t length)
{
    OGQUICBuffer *input;
    if (tls->state == OGTLSStateFailed || level < 0 || level >= OGQUICLevelCount) return 0;
    input = &tls->input[level];
    if (!OGQUICBufferAppend(input, bytes, length)) return OGTLSFail(tls, "out of memory");
    while (input->length >= 4) {
        uint8_t type = input->data[0], transcript[32];
        size_t size = OGTLSRead24(input->data + 1);
        const uint8_t *body = input->data + 4;
        int ok = 1;
        if (size > 65536) return OGTLSFail(tls, "handshake message too large");
        if (input->length < 4 + size) break;
        if (type == OGTLSNewSessionTicket && tls->state == OGTLSStateComplete) {
            OGQUICBufferConsume(input, 4 + size);
            continue;
        }
        OGTLSTranscriptHash(tls, transcript);
        SHA256_Update(&tls->transcript, input->data, 4 + size);
        if (type == OGTLSServerHello && tls->state == OGTLSStateServerHello && level == OGQUICLevelInitial) ok = OGTLSHandleServerHello(tls, body, size);
        else if (type == OGTLSEncryptedExtensions && tls->state == OGTLSStateEncryptedExtensions && level == OGQUICLevelHandshake) ok = OGTLSHandleEncryptedExtensions(tls, body, size);
        else if (type == OGTLSCertificateRequest && tls->state == OGTLSStateCertificate && level == OGQUICLevelHandshake) ok = OGTLSHandleCertificateRequest(tls, body, size);
        else if (type == OGTLSCertificate && tls->state == OGTLSStateCertificate && level == OGQUICLevelHandshake) ok = OGTLSHandleCertificate(tls, body, size);
        else if (type == OGTLSCertificateVerify && tls->state == OGTLSStateCertificateVerify && level == OGQUICLevelHandshake) ok = OGTLSHandleCertificateVerify(tls, body, size, transcript);
        else if (type == OGTLSFinished && tls->state == OGTLSStateFinished && level == OGQUICLevelHandshake) ok = OGTLSHandleFinished(tls, body, size, transcript);
        else ok = OGTLSFail(tls, "unexpected handshake message");
        crypto_wipe(transcript, sizeof(transcript));
        if (!ok) return 0;
        OGQUICBufferConsume(input, 4 + size);
    }
    return 1;
}

OGQUICBuffer *OGQUICTLSOutput(OGQUICTLS *tls, int level)
{
    return level >= 0 && level < OGQUICLevelCount ? &tls->output[level] : NULL;
}

int OGQUICTLSSecrets(const OGQUICTLS *tls, int level, uint8_t clientSecret[32], uint8_t serverSecret[32])
{
    if (level <= OGQUICLevelInitial || level >= OGQUICLevelCount || !tls->secretsReady[level]) return 0;
    memcpy(clientSecret, tls->clientSecrets[level], 32);
    memcpy(serverSecret, tls->serverSecrets[level], 32);
    return 1;
}

int OGQUICTLSExportKeyingMaterial(const OGQUICTLS *tls, const uint8_t *label, size_t labelLength, const uint8_t *context, size_t contextLength, uint8_t *out, size_t length)
{
    uint8_t secret[32], hash[32];
    if (tls->state != OGTLSStateComplete || !labelLength || labelLength > 249 || !length || length > 255 * 32) return 0;
    SHA256((const unsigned char *)"", 0, hash);
    OGTLSExpandLabel(tls->exporterSecret, label, labelLength, hash, sizeof(hash), secret, sizeof(secret));
    SHA256(contextLength ? context : (const uint8_t *)"", contextLength, hash);
    OGQUICHKDFExpandLabel(secret, "exporter", hash, sizeof(hash), out, length);
    crypto_wipe(secret, sizeof(secret));
    crypto_wipe(hash, sizeof(hash));
    return 1;
}

int OGQUICTLSCipher(const OGQUICTLS *tls)
{
    return tls->cipher;
}

int OGQUICTLSComplete(const OGQUICTLS *tls)
{
    return tls->state == OGTLSStateComplete;
}

const uint8_t *OGQUICTLSPeerTransportParameters(const OGQUICTLS *tls, size_t *length)
{
    *length = tls->peerParametersLength;
    return tls->peerParameters;
}

int OGQUICTLSPeerCertificateHash(const OGQUICTLS *tls, uint8_t out[32])
{
    if (!tls || !tls->hasPeerHash) return 0;
    memcpy(out, tls->peerHash, 32);
    return 1;
}

int OGQUICTLSCertificateChanged(const OGQUICTLS *tls)
{
    return tls && tls->certificateChanged;
}

const char *OGQUICTLSError(const OGQUICTLS *tls)
{
    return tls->error;
}
