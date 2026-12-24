#include "VLESSHappCrypto.h"
#include "VLESSHappKeys.h"
#include "VLESSEncoding.h"
#include "monocypher.h"
#include <openssl/evp.h>
#include <openssl/rsa.h>
#include <openssl/x509.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

enum {
    VLHappPayloadLimit = 1048576,
    VLHappNonceLength = 12,
    VLHappSaltOffset = 14,
    VLHappSaltLength = 8,
    VLHappMarkerHalf = 4,
    VLHappSessionKeyLength = 32,
    VLHappTagLength = 16
};

typedef struct {
    uint8_t *data;
    size_t length;
} VLHappBytes;

static void VLHappRelease(VLHappBytes *bytes)
{
    if (bytes->data) crypto_wipe(bytes->data, bytes->length);
    free(bytes->data);
    bytes->data = NULL;
    bytes->length = 0;
}

static int VLHappDecode(const char *text, size_t length, VLHappBytes *out)
{
    size_t written = 0;
    out->data = malloc(length / 4 * 3 + 4);
    out->length = 0;
    if (!out->data) return 0;
    while (length && text[length - 1] == '=') length--;
    if (!VLDecodeBase64Bytes(text, length, out->data, length / 4 * 3 + 3, &written)) {
        free(out->data);
        out->data = NULL;
        return 0;
    }
    out->length = written;
    return 1;
}

static EVP_PKEY *VLHappLoadKey(const char *encoded)
{
    VLHappBytes der;
    const unsigned char *cursor;
    EVP_PKEY *key;
    if (!VLHappDecode(encoded, strlen(encoded), &der)) return NULL;
    cursor = der.data;
    key = d2i_AutoPrivateKey(NULL, &cursor, (long)der.length);
    VLHappRelease(&der);
    return key;
}

static int VLHappUnwrap(EVP_PKEY *key, const uint8_t *sealed, size_t sealedLength, VLHappBytes *out)
{
    EVP_PKEY_CTX *context = EVP_PKEY_CTX_new(key, NULL);
    size_t block = (size_t)EVP_PKEY_get_size(key);
    size_t produced = 0;
    int opened = context && block && sealedLength && sealedLength % block == 0 && EVP_PKEY_decrypt_init(context) == 1 &&
        EVP_PKEY_CTX_set_rsa_padding(context, RSA_PKCS1_PADDING) == 1;
    out->data = opened ? malloc(sealedLength + 1) : NULL;
    out->length = 0;
    if (opened && !out->data) opened = 0;
    if (opened) EVP_PKEY_CTX_ctrl_str(context, "rsa_pkcs1_implicit_rejection", "0");
    for (size_t offset = 0; opened && offset < sealedLength; offset += block) {
        size_t length = sealedLength - produced;
        opened = EVP_PKEY_decrypt(context, out->data + produced, &length, sealed + offset, block) == 1;
        if (opened) produced += length;
    }
    EVP_PKEY_CTX_free(context);
    if (!opened) {
        if (out->data) crypto_wipe(out->data, sealedLength);
        free(out->data);
        out->data = NULL;
        return 0;
    }
    out->length = produced;
    out->data[produced] = 0;
    return 1;
}

static char *VLHappText(VLHappBytes *bytes)
{
    char *text;
    if (!bytes->length || memchr(bytes->data, 0, bytes->length)) return NULL;
    text = malloc(bytes->length + 1);
    if (!text) return NULL;
    memcpy(text, bytes->data, bytes->length);
    text[bytes->length] = 0;
    return text;
}

static char *VLHappOpenLegacy(int generation, const char *payload)
{
    VLHappBytes sealed = {NULL, 0}, opened = {NULL, 0};
    EVP_PKEY *key = VLHappLoadKey(VLHappLegacyKeys[generation - 1]);
    char *text = NULL;
    if (key && VLHappDecode(payload, strlen(payload), &sealed) && VLHappUnwrap(key, sealed.data, sealed.length, &opened))
        text = VLHappText(&opened);
    VLHappRelease(&sealed);
    VLHappRelease(&opened);
    EVP_PKEY_free(key);
    return text;
}

static void VLHappSwapPairs(uint8_t *bytes, size_t length)
{
    for (size_t i = 0; i + 1 < length; i += 2) {
        uint8_t first = bytes[i];
        bytes[i] = bytes[i + 1];
        bytes[i + 1] = first;
    }
}

static void VLHappSwapHalves(uint8_t *bytes, size_t length)
{
    for (size_t i = 0; i + 4 <= length; i += 4) {
        uint8_t first = bytes[i], second = bytes[i + 1];
        bytes[i] = bytes[i + 2];
        bytes[i + 1] = bytes[i + 3];
        bytes[i + 2] = first;
        bytes[i + 3] = second;
    }
}

static char *VLHappOpenBody(EVP_PKEY *key, const uint8_t *body, size_t length, int salted)
{
    size_t lengthStart = salted ? VLHappSaltOffset + VLHappSaltLength : VLHappNonceLength;
    size_t cursor = lengthStart, segment = 0;
    const uint8_t *salt = salted ? body + VLHappSaltOffset : NULL;
    VLHappBytes wrapped = {NULL, 0}, unwrapped = {NULL, 0}, session = {NULL, 0}, sealed = {NULL, 0}, encoded = {NULL, 0}, plain = {NULL, 0};
    crypto_aead_ctx context;
    char *text = NULL;
    if (length <= lengthStart) return NULL;
    while (cursor < length && body[cursor] >= '0' && body[cursor] <= '9') {
        segment = segment * 10 + (size_t)(body[cursor++] - '0');
        if (segment > VLHappPayloadLimit) return NULL;
    }
    if (cursor == lengthStart || cursor >= length || segment > length - cursor - 1) return NULL;
    if (!VLHappDecode((const char *)body + cursor + 1 + segment, length - cursor - 1 - segment, &wrapped) ||
        !VLHappUnwrap(key, wrapped.data, wrapped.length, &unwrapped)) goto done;
    VLHappSwapPairs(unwrapped.data, unwrapped.length);
    if (!VLHappDecode((const char *)unwrapped.data, unwrapped.length, &session) || session.length != VLHappSessionKeyLength) goto done;
    if (salt) {
        for (size_t i = 0; i < session.length; i++) session.data[i] ^= salt[i % VLHappSaltLength];
    }
    if (!VLHappDecode((const char *)body + cursor + 1, segment, &sealed) || sealed.length <= VLHappTagLength) goto done;
    encoded.length = sealed.length - VLHappTagLength;
    encoded.data = malloc(encoded.length);
    if (!encoded.data) goto done;
    crypto_aead_init_ietf(&context, session.data, body);
    if (crypto_aead_read(&context, encoded.data, sealed.data + encoded.length, NULL, 0, sealed.data, encoded.length) != 0) {
        crypto_wipe(&context, sizeof(context));
        goto done;
    }
    crypto_wipe(&context, sizeof(context));
    VLHappSwapPairs(encoded.data, encoded.length);
    if (VLHappDecode((const char *)encoded.data, encoded.length, &plain)) text = VLHappText(&plain);
done:
    VLHappRelease(&wrapped);
    VLHappRelease(&unwrapped);
    VLHappRelease(&session);
    VLHappRelease(&sealed);
    VLHappRelease(&encoded);
    VLHappRelease(&plain);
    return text;
}

static char *VLHappOpenMarked(const char *payload)
{
    size_t length = strlen(payload);
    uint8_t *shuffled;
    char marker[2 * VLHappMarkerHalf + 1];
    EVP_PKEY *key = NULL;
    char *text = NULL;
    if (length < 2 * VLHappMarkerHalf + VLHappNonceLength + 2 || length > VLHappPayloadLimit) return NULL;
    shuffled = malloc(length);
    if (!shuffled) return NULL;
    memcpy(shuffled, payload, length);
    VLHappSwapHalves(shuffled, length);
    memcpy(marker, shuffled, VLHappMarkerHalf);
    memcpy(marker + VLHappMarkerHalf, shuffled + length - VLHappMarkerHalf, VLHappMarkerHalf);
    marker[2 * VLHappMarkerHalf] = 0;
    for (size_t i = 0; i < sizeof(VLHappMarkedKeys) / sizeof(VLHappMarkedKeys[0]) && !key; i++) {
        if (strcmp(VLHappMarkedKeys[i].marker, marker) == 0) key = VLHappLoadKey(VLHappMarkedKeys[i].key);
    }
    if (key) {
        const uint8_t *body = shuffled + VLHappMarkerHalf;
        size_t bodyLength = length - 2 * VLHappMarkerHalf;
        int salted = body[VLHappNonceLength] < '0' || body[VLHappNonceLength] > '9';
        text = VLHappOpenBody(key, body, bodyLength, salted);
        if (!text) text = VLHappOpenBody(key, body, bodyLength, !salted);
    }
    EVP_PKEY_free(key);
    free(shuffled);
    return text;
}

int VLHappEnvelopeGeneration(const char *path, const char **payload)
{
    static const char *const prefixes[5] = {"crypt/", "crypt2/", "crypt3/", "crypt4/", "crypt5/"};
    for (int i = 0; i < 5; i++) {
        size_t length = strlen(prefixes[i]);
        if (strncmp(path, prefixes[i], length) == 0) {
            *payload = path + length;
            return i + 1;
        }
    }
    return 0;
}

char *VLHappOpenEnvelope(int generation, const char *payload)
{
    if (!payload || strlen(payload) > VLHappPayloadLimit) return NULL;
    if (generation >= 1 && generation <= 4) return VLHappOpenLegacy(generation, payload);
    if (generation == 5) return VLHappOpenMarked(payload);
    return NULL;
}
