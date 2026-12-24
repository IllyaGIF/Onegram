#include "VLESSEncryption.h"
#include "VLESSBLAKE3.h"
#include "VLESSEncoding.h"
#include "VLESSMLKEM.h"
#include "OGCoreSupport.h"
#include "monocypher.h"
#include <openssl/evp.h>
#include <openssl/rand.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

enum {
    VLEncryptionKeyLimit = 8,
    VLEncryptionPaddingLimit = 8,
    VLEncryptionTagLength = 16,
    VLEncryptionHeaderLength = 5,
    VLEncryptionLengthBlock = 18,
    VLEncryptionIVLength = 16,
    VLEncryptionChunk = 8192,
    VLEncryptionRecordMinimum = 17,
    VLEncryptionRecordMaximum = 16640,
    VLEncryptionExchangeLength = VLEncryptionLengthBlock + VL_MLKEM_PUBLIC_BYTES + 32 + VLEncryptionTagLength,
    VLEncryptionReplyLength = VL_MLKEM_CIPHER_BYTES + 32 + VLEncryptionTagLength,
    VLEncryptionTicketLength = 16,
    VLEncryptionUnitedLength = 96,
    VLEncryptionPaddingMaximum = VLEncryptionLengthBlock + 65535,
    VLEncryptionReadChunk = 16384,
    VLEncryptionClientLimit = 64
};

typedef enum {
    VLEncryptionStageRandom = 0,
    VLEncryptionStagePadding,
    VLEncryptionStageRecords
} VLEncryptionStage;

typedef struct {
    int aes;
    uint8_t key[32];
    uint8_t nonce[12];
    EVP_CIPHER_CTX *context;
} VLEncryptionAEAD;

typedef struct {
    EVP_CIPHER_CTX *context;
} VLEncryptionCTR;

typedef struct {
    int32_t chance;
    int32_t from;
    int32_t to;
} VLEncryptionRange;

typedef struct {
    VLEncryptionMode mode;
    int resumable;
    size_t keyCount;
    uint8_t keys[VLEncryptionKeyLimit][VL_MLKEM_PUBLIC_BYTES];
    size_t keyLengths[VLEncryptionKeyLimit];
    VLEncryptionRange lengths[VLEncryptionPaddingLimit];
    size_t lengthCount;
    VLEncryptionRange gaps[VLEncryptionPaddingLimit];
    size_t gapCount;
} VLEncryptionOptions;

struct VLEncryptionClient {
    VLEncryptionOptions options;
    char *identity;
    int useAES;
    int references;
    uint8_t hashes[VLEncryptionKeyLimit][VL_BLAKE3_LEN];
    size_t relaysLength;
    pthread_mutex_t lock;
    time_t expires;
    uint8_t sessionKey[64];
    uint8_t ticket[VLEncryptionTicketLength];
};

struct VLEncryption {
    VLEncryptionClient *client;
    OGCoreStream lower;
    uint8_t united[VLEncryptionUnitedLength];
    VLEncryptionAEAD sealer;
    VLEncryptionAEAD opener;
    int openerReady;
    int resumed;
    int confirmed;
    int stale;
    int failed;
    int passThrough;
    VLEncryptionStage stage;
    size_t peerPadding;
    uint8_t *prelude;
    size_t preludeLength;
    int masked;
    VLEncryptionCTR outgoingMask;
    VLEncryptionCTR incomingMask;
    int incomingMaskReady;
    size_t outgoingSkip;
    size_t incomingSkip;
    uint8_t outgoingHeader[VLEncryptionHeaderLength];
    size_t outgoingHeaderLength;
    uint8_t incomingHeader[VLEncryptionHeaderLength];
    size_t incomingHeaderLength;
    uint8_t serverRandom[VLEncryptionIVLength];
    size_t serverRandomLength;
    uint8_t *raw;
    size_t rawStart;
    size_t rawEnd;
    size_t rawCapacity;
    uint8_t *plain;
    size_t plainStart;
    size_t plainEnd;
    size_t plainCapacity;
};

static pthread_mutex_t VLEncryptionRegistryLock = PTHREAD_MUTEX_INITIALIZER;
static VLEncryptionClient *VLEncryptionRegistry[VLEncryptionClientLimit];

static const uint8_t VLEncryptionMaximumNonce[12] = {255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255};

static void VLEncryptionDerive(const uint8_t *context, size_t contextLength, const uint8_t *material, size_t materialLength, uint8_t out[32])
{
    VLBLAKE3DeriveKey(context, contextLength, material, materialLength, out);
}

static int VLEncryptionAEADStart(VLEncryptionAEAD *aead, const uint8_t *context, size_t contextLength,
                                 const uint8_t *material, size_t materialLength, int aes)
{
    if (aead->context) EVP_CIPHER_CTX_free(aead->context);
    memset(aead, 0, sizeof(*aead));
    aead->aes = aes;
    VLEncryptionDerive(context, contextLength, material, materialLength, aead->key);
    if (!aes) return 1;
    aead->context = EVP_CIPHER_CTX_new();
    return aead->context != NULL;
}

static void VLEncryptionAEADStop(VLEncryptionAEAD *aead)
{
    if (aead->context) EVP_CIPHER_CTX_free(aead->context);
    crypto_wipe(aead, sizeof(*aead));
}

static const uint8_t *VLEncryptionNextNonce(VLEncryptionAEAD *aead)
{
    for (int i = 11; i >= 0; i--) {
        if (++aead->nonce[i] != 0) break;
    }
    return aead->nonce;
}

static int VLEncryptionSeal(VLEncryptionAEAD *aead, const uint8_t *nonce, const uint8_t *aad, size_t aadLength,
                            const uint8_t *plain, size_t length, uint8_t *out)
{
    int produced = 0;
    if (!nonce) nonce = VLEncryptionNextNonce(aead);
    if (!aead->aes) {
        crypto_aead_ctx context;
        crypto_aead_init_ietf(&context, aead->key, nonce);
        crypto_aead_write(&context, out, out + length, aad, aadLength, plain, length);
        crypto_wipe(&context, sizeof(context));
        return 1;
    }
    if (EVP_EncryptInit_ex(aead->context, EVP_aes_256_gcm(), NULL, NULL, NULL) != 1 ||
        EVP_CIPHER_CTX_ctrl(aead->context, EVP_CTRL_GCM_SET_IVLEN, 12, NULL) != 1 ||
        EVP_EncryptInit_ex(aead->context, NULL, NULL, aead->key, nonce) != 1) return 0;
    if (aadLength && EVP_EncryptUpdate(aead->context, NULL, &produced, aad, (int)aadLength) != 1) return 0;
    if (length && EVP_EncryptUpdate(aead->context, out, &produced, plain, (int)length) != 1) return 0;
    if (EVP_EncryptFinal_ex(aead->context, out + length, &produced) != 1) return 0;
    return EVP_CIPHER_CTX_ctrl(aead->context, EVP_CTRL_GCM_GET_TAG, VLEncryptionTagLength, out + length) == 1;
}

static int VLEncryptionUnseal(VLEncryptionAEAD *aead, const uint8_t *nonce, const uint8_t *aad, size_t aadLength,
                              uint8_t *sealed, size_t sealedLength)
{
    size_t length;
    int produced = 0;
    if (sealedLength < VLEncryptionTagLength) return 0;
    length = sealedLength - VLEncryptionTagLength;
    if (!nonce) nonce = VLEncryptionNextNonce(aead);
    if (!aead->aes) {
        crypto_aead_ctx context;
        int result;
        crypto_aead_init_ietf(&context, aead->key, nonce);
        result = crypto_aead_read(&context, sealed, sealed + length, aad, aadLength, sealed, length);
        crypto_wipe(&context, sizeof(context));
        return result == 0;
    }
    if (EVP_DecryptInit_ex(aead->context, EVP_aes_256_gcm(), NULL, NULL, NULL) != 1 ||
        EVP_CIPHER_CTX_ctrl(aead->context, EVP_CTRL_GCM_SET_IVLEN, 12, NULL) != 1 ||
        EVP_DecryptInit_ex(aead->context, NULL, NULL, aead->key, nonce) != 1) return 0;
    if (aadLength && EVP_DecryptUpdate(aead->context, NULL, &produced, aad, (int)aadLength) != 1) return 0;
    if (length && EVP_DecryptUpdate(aead->context, sealed, &produced, sealed, (int)length) != 1) return 0;
    if (EVP_CIPHER_CTX_ctrl(aead->context, EVP_CTRL_GCM_SET_TAG, VLEncryptionTagLength, sealed + length) != 1) return 0;
    return EVP_DecryptFinal_ex(aead->context, sealed + length, &produced) == 1;
}

static int VLEncryptionCTRStart(VLEncryptionCTR *stream, const uint8_t *material, size_t materialLength, const uint8_t iv[VLEncryptionIVLength])
{
    uint8_t key[32];
    int started;
    VLEncryptionDerive((const uint8_t *)"VLESS", 5, material, materialLength, key);
    if (stream->context) EVP_CIPHER_CTX_free(stream->context);
    stream->context = EVP_CIPHER_CTX_new();
    started = stream->context && EVP_EncryptInit_ex(stream->context, EVP_aes_256_ctr(), NULL, key, iv) == 1;
    crypto_wipe(key, sizeof(key));
    return started;
}

static int VLEncryptionCTRApply(VLEncryptionCTR *stream, uint8_t *out, const uint8_t *in, size_t length)
{
    int produced = 0;
    return !length || EVP_EncryptUpdate(stream->context, out, &produced, in, (int)length) == 1;
}

static void VLEncryptionCTRStop(VLEncryptionCTR *stream)
{
    if (stream->context) EVP_CIPHER_CTX_free(stream->context);
    stream->context = NULL;
}

static size_t VLEncryptionRecordLength(const uint8_t header[VLEncryptionHeaderLength], int *valid)
{
    size_t length = ((size_t)header[3] << 8) | header[4];
    if (header[0] != 23 || header[1] != 3 || header[2] != 3) length = 0;
    *valid = length >= VLEncryptionRecordMinimum && length <= VLEncryptionRecordMaximum;
    return length;
}

static int32_t VLEncryptionBetween(int32_t from, int32_t to)
{
    if (from > to) {
        int32_t swap = from;
        from = to;
        to = swap;
    }
    if (to - from < 2) return from;
    return from + (int32_t)OGCoreRandomUniform((uint32_t)(to - from));
}

static int32_t VLEncryptionDraw(const VLEncryptionRange *range)
{
    if (range->chance < VLEncryptionBetween(0, 100)) return 0;
    return VLEncryptionBetween(range->from, range->to);
}

static int VLEncryptionParseRange(const char *text, size_t length, VLEncryptionRange *range)
{
    int32_t values[3];
    size_t offset = 0;
    for (int i = 0; i < 3; i++) {
        int64_t value = 0;
        size_t digits = 0;
        while (offset < length && text[offset] >= '0' && text[offset] <= '9') {
            value = value * 10 + (text[offset++] - '0');
            if (value > 1000000 || ++digits > 7) return 0;
        }
        if (!digits) return 0;
        if (i < 2) {
            if (offset >= length || text[offset++] != '-') return 0;
        }
        values[i] = (int32_t)value;
    }
    if (offset != length) return 0;
    range->chance = values[0];
    range->from = values[1];
    range->to = values[2];
    return 1;
}

static int VLEncryptionParse(const char *text, VLEncryptionOptions *options)
{
    static const char prefix[] = "mlkem768x25519plus.";
    const char *cursor;
    size_t index = 0;
    size_t paddingIndex = 0;
    int64_t paddingTotal = 0;
    int keysStarted = 0;
    memset(options, 0, sizeof(*options));
    if (!text || strncmp(text, prefix, sizeof(prefix) - 1) != 0) return 0;
    cursor = text + sizeof(prefix) - 1;
    for (;; index++) {
        const char *dot = strchr(cursor, '.');
        size_t length = dot ? (size_t)(dot - cursor) : strlen(cursor);
        if (index == 0) {
            if (length == 6 && memcmp(cursor, "native", 6) == 0) options->mode = VLEncryptionModeNative;
            else if (length == 6 && memcmp(cursor, "xorpub", 6) == 0) options->mode = VLEncryptionModeXorPublic;
            else if (length == 6 && memcmp(cursor, "random", 6) == 0) options->mode = VLEncryptionModeRandom;
            else return 0;
        } else if (index == 1) {
            if (length == 4 && memcmp(cursor, "0rtt", 4) == 0) options->resumable = 1;
            else if (length != 4 || memcmp(cursor, "1rtt", 4) != 0) return 0;
        } else if (length < 20) {
            VLEncryptionRange range;
            if (keysStarted || !VLEncryptionParseRange(cursor, length, &range)) return 0;
            if (paddingIndex == 0 && (range.chance < 100 || range.from < 35 || range.to < 35)) return 0;
            if (paddingIndex % 2 == 0) {
                if (options->lengthCount == VLEncryptionPaddingLimit) return 0;
                options->lengths[options->lengthCount++] = range;
                paddingTotal += range.from > range.to ? range.from : range.to;
            } else {
                if (options->gapCount == VLEncryptionPaddingLimit) return 0;
                options->gaps[options->gapCount++] = range;
            }
            paddingIndex++;
        } else {
            size_t written = 0;
            if (options->keyCount == VLEncryptionKeyLimit) return 0;
            if (!VLDecodeBase64Bytes(cursor, length, options->keys[options->keyCount], VL_MLKEM_PUBLIC_BYTES, &written)) return 0;
            if (written != 32 && written != VL_MLKEM_PUBLIC_BYTES) return 0;
            if (written == VL_MLKEM_PUBLIC_BYTES && !VLMLKEMCheckPublicKey(options->keys[options->keyCount])) return 0;
            options->keyLengths[options->keyCount++] = written;
            keysStarted = 1;
        }
        if (!dot) break;
        cursor = dot + 1;
    }
    return index >= 2 && options->keyCount > 0 && paddingTotal <= VLEncryptionPaddingMaximum;
}

int VLEncryptionIsPlain(const char *text)
{
    return !text || !text[0] || strcmp(text, "none") == 0;
}

int VLEncryptionValidate(const char *text)
{
    VLEncryptionOptions *options = malloc(sizeof(*options));
    int valid;
    if (!options) return 0;
    valid = VLEncryptionParse(text, options);
    crypto_wipe(options, sizeof(*options));
    free(options);
    return valid;
}

int VLEncryptionHardwareAES(void)
{
#if defined(__aarch64__) || defined(__x86_64__)
    return 1;
#else
    return 0;
#endif
}

static VLEncryptionClient *VLEncryptionClientCreate(const char *identity, const char *text, int useAES)
{
    VLEncryptionClient *client = calloc(1, sizeof(*client));
    if (!client) return NULL;
    if (!VLEncryptionParse(text, &client->options) || !(client->identity = strdup(identity)) ||
        pthread_mutex_init(&client->lock, NULL) != 0) {
        free(client->identity);
        free(client);
        return NULL;
    }
    client->useAES = useAES;
    client->references = 1;
    for (size_t i = 0; i < client->options.keyCount; i++) {
        size_t length = client->options.keyLengths[i];
        VLBLAKE3Hash(client->options.keys[i], length, client->hashes[i]);
        client->relaysLength += (length == 32 ? 32 : VL_MLKEM_CIPHER_BYTES) + 32;
    }
    client->relaysLength -= 32;
    return client;
}

VLEncryptionClient *VLEncryptionClientShared(const char *scope, const char *text, int useAES)
{
    VLEncryptionClient *client = NULL;
    size_t length;
    char *identity;
    int vacant = -1;
    if (!scope || !text) return NULL;
    length = strlen(scope) + strlen(text) + 4;
    identity = malloc(length);
    if (!identity) return NULL;
    snprintf(identity, length, "%d|%s|%s", useAES ? 1 : 0, scope, text);
    pthread_mutex_lock(&VLEncryptionRegistryLock);
    for (int i = 0; i < VLEncryptionClientLimit; i++) {
        VLEncryptionClient *candidate = VLEncryptionRegistry[i];
        if (!candidate) {
            if (vacant < 0) vacant = i;
        } else if (strcmp(candidate->identity, identity) == 0) {
            client = candidate;
            break;
        }
    }
    if (!client) {
        client = VLEncryptionClientCreate(identity, text, useAES);
        if (client) {
            if (vacant < 0) {
                vacant = (int)OGCoreRandomUniform(VLEncryptionClientLimit);
                VLEncryptionRegistry[vacant]->references--;
                if (!VLEncryptionRegistry[vacant]->references) {
                    pthread_mutex_destroy(&VLEncryptionRegistry[vacant]->lock);
                    free(VLEncryptionRegistry[vacant]->identity);
                    crypto_wipe(VLEncryptionRegistry[vacant], sizeof(VLEncryptionClient));
                    free(VLEncryptionRegistry[vacant]);
                }
            }
            VLEncryptionRegistry[vacant] = client;
        }
    }
    if (client) client->references++;
    pthread_mutex_unlock(&VLEncryptionRegistryLock);
    free(identity);
    return client;
}

void VLEncryptionClientRelease(VLEncryptionClient *client)
{
    int last;
    if (!client) return;
    pthread_mutex_lock(&VLEncryptionRegistryLock);
    last = --client->references == 0;
    pthread_mutex_unlock(&VLEncryptionRegistryLock);
    if (!last) return;
    pthread_mutex_destroy(&client->lock);
    free(client->identity);
    crypto_wipe(client, sizeof(*client));
    free(client);
}

VLEncryptionMode VLEncryptionClientMode(const VLEncryptionClient *client)
{
    return client->options.mode;
}

static int VLEncryptionLowerWrite(VLEncryption *encryption, const uint8_t *bytes, size_t length)
{
    return encryption->lower.write(encryption->lower.context, bytes, length) != 0;
}

static int VLEncryptionLowerReadExactly(VLEncryption *encryption, uint8_t *bytes, size_t length)
{
    size_t received = 0;
    while (received < length) {
        ssize_t count = encryption->lower.read(encryption->lower.context, bytes + received, length - received);
        if (count == OGCoreStreamAgain) continue;
        if (count <= 0) return 0;
        received += (size_t)count;
    }
    return 1;
}

static int VLEncryptionKeyPair(uint8_t privateKey[32], uint8_t publicKey[32])
{
    if (RAND_bytes(privateKey, 32) != 1) return 0;
    crypto_x25519_public_key(publicKey, privateKey);
    return 1;
}

static int VLEncryptionAgree(uint8_t shared[32], const uint8_t privateKey[32], const uint8_t publicKey[32])
{
    static const uint8_t zero[32] = {0};
    crypto_x25519(shared, privateKey, publicKey);
    return crypto_verify32(shared, zero) != 0;
}

static int VLEncryptionBuildRelays(VLEncryptionClient *client, const uint8_t iv[VLEncryptionIVLength], uint8_t *relays, uint8_t staticKey[32])
{
    VLEncryptionCTR chain = {NULL};
    int built = 1;
    for (size_t i = 0; i < client->options.keyCount && built; i++) {
        const uint8_t *key = client->options.keys[i];
        size_t keyLength = client->options.keyLengths[i];
        size_t width = keyLength == 32 ? 32 : VL_MLKEM_CIPHER_BYTES;
        if (keyLength == 32) {
            uint8_t privateKey[32];
            built = VLEncryptionKeyPair(privateKey, relays) && VLEncryptionAgree(staticKey, privateKey, key);
            crypto_wipe(privateKey, sizeof(privateKey));
        } else {
            built = VLMLKEMEncapsulate(relays, staticKey, key);
        }
        if (built && client->options.mode != VLEncryptionModeNative) {
            VLEncryptionCTR mask = {NULL};
            built = VLEncryptionCTRStart(&mask, key, keyLength, iv) && VLEncryptionCTRApply(&mask, relays, relays, width);
            VLEncryptionCTRStop(&mask);
        }
        if (built && chain.context) built = VLEncryptionCTRApply(&chain, relays, relays, 32);
        if (!built || i + 1 == client->options.keyCount) break;
        built = VLEncryptionCTRStart(&chain, staticKey, 32, iv) && VLEncryptionCTRApply(&chain, relays + width, client->hashes[i + 1], 32);
        relays += width + 32;
    }
    VLEncryptionCTRStop(&chain);
    return built;
}

static void VLEncryptionSleep(int32_t milliseconds)
{
    if (milliseconds > 0) usleep((useconds_t)milliseconds * 1000);
}

static int VLEncryptionResume(VLEncryption *encryption, VLEncryptionAEAD *staticAEAD, uint8_t *hello, size_t prefixLength, const uint8_t staticKey[32])
{
    VLEncryptionClient *client = encryption->client;
    uint8_t ticket[VLEncryptionTicketLength];
    uint8_t length[2] = {0, 32};
    int available = 0;
    if (!client->options.resumable) return 0;
    pthread_mutex_lock(&client->lock);
    if (time(NULL) < client->expires) {
        memcpy(encryption->united, client->sessionKey, 64);
        memcpy(ticket, client->ticket, sizeof(ticket));
        available = 1;
    }
    pthread_mutex_unlock(&client->lock);
    if (!available) return 0;
    memcpy(encryption->united + 64, staticKey, 32);
    encryption->preludeLength = prefixLength + VLEncryptionLengthBlock + 32;
    if (!VLEncryptionSeal(staticAEAD, NULL, NULL, 0, length, 2, hello + prefixLength) ||
        !VLEncryptionSeal(staticAEAD, NULL, NULL, 0, ticket, sizeof(ticket), hello + prefixLength + VLEncryptionLengthBlock) ||
        !VLEncryptionAEADStart(&encryption->sealer, hello + prefixLength + VLEncryptionLengthBlock, 32,
                               encryption->united, VLEncryptionUnitedLength, client->useAES) ||
        !(encryption->prelude = malloc(encryption->preludeLength))) return -1;
    memcpy(encryption->prelude, hello, encryption->preludeLength);
    if (client->options.mode == VLEncryptionModeRandom) {
        if (!VLEncryptionCTRStart(&encryption->outgoingMask, encryption->united, VLEncryptionUnitedLength, hello)) return -1;
        encryption->masked = 1;
        encryption->outgoingSkip = encryption->preludeLength;
        encryption->incomingSkip = VLEncryptionIVLength;
    }
    encryption->resumed = 1;
    encryption->stage = VLEncryptionStageRandom;
    return 1;
}

static VLEncryptionFailure VLEncryptionHandshake(VLEncryption *encryption)
{
    VLEncryptionClient *client = encryption->client;
    const VLEncryptionOptions *options = &client->options;
    static const VLEncryptionRange defaultLengths[2] = {{100, 111, 1111}, {50, 0, 3333}};
    static const VLEncryptionRange defaultGaps[1] = {{75, 0, 111}};
    const VLEncryptionRange *lengthRanges = options->lengthCount ? options->lengths : defaultLengths;
    const VLEncryptionRange *gapRanges = options->lengthCount ? options->gaps : defaultGaps;
    size_t lengthCount = options->lengthCount ? options->lengthCount : 2;
    size_t gapCount = options->lengthCount ? options->gapCount : 1;
    size_t prefixLength = VLEncryptionIVLength + client->relaysLength;
    size_t pieces[VLEncryptionPaddingLimit];
    int32_t gaps[VLEncryptionPaddingLimit];
    size_t paddingLength = 0, helloLength, offset = 0;
    uint8_t *hello = NULL, *exchange, *padding;
    uint8_t staticKey[32], ephemeralPrivate[32], shared[64];
    uint8_t *decapsulationKey = NULL, *offered = NULL;
    uint8_t reply[VLEncryptionReplyLength], ticket[32], lengthBlock[VLEncryptionLengthBlock];
    uint8_t encoded[2];
    VLEncryptionAEAD staticAEAD;
    VLEncryptionFailure failure = VLEncryptionFailureKey;
    int resumed;
    uint32_t seconds;
    memset(&staticAEAD, 0, sizeof(staticAEAD));
    for (size_t i = 0; i < lengthCount; i++) {
        pieces[i] = (size_t)VLEncryptionDraw(&lengthRanges[i]);
        paddingLength += pieces[i];
    }
    for (size_t i = 0; i < gapCount; i++) gaps[i] = VLEncryptionDraw(&gapRanges[i]);
    if (paddingLength < VLEncryptionLengthBlock + VLEncryptionTagLength + 1) goto done;
    helloLength = prefixLength + VLEncryptionExchangeLength + paddingLength;
    hello = calloc(1, helloLength);
    decapsulationKey = malloc(VL_MLKEM_PRIVATE_BYTES);
    offered = malloc(VL_MLKEM_PUBLIC_BYTES + 32);
    if (!hello || !decapsulationKey || !offered || RAND_bytes(hello, VLEncryptionIVLength) != 1) goto done;
    if (!VLEncryptionBuildRelays(client, hello, hello + VLEncryptionIVLength, staticKey) ||
        !VLEncryptionAEADStart(&staticAEAD, hello, VLEncryptionIVLength, staticKey, 32, client->useAES)) goto done;
    resumed = VLEncryptionResume(encryption, &staticAEAD, hello, prefixLength, staticKey);
    if (resumed) {
        failure = resumed > 0 ? VLEncryptionOK : VLEncryptionFailureKey;
        goto done;
    }
    exchange = hello + prefixLength;
    padding = exchange + VLEncryptionExchangeLength;
    encoded[0] = (uint8_t)((VLEncryptionExchangeLength - VLEncryptionLengthBlock) >> 8);
    encoded[1] = (uint8_t)(VLEncryptionExchangeLength - VLEncryptionLengthBlock);
    if (!VLMLKEMKeyPair(exchange + VLEncryptionLengthBlock, decapsulationKey) ||
        !VLEncryptionKeyPair(ephemeralPrivate, exchange + VLEncryptionLengthBlock + VL_MLKEM_PUBLIC_BYTES)) goto done;
    memcpy(offered, exchange + VLEncryptionLengthBlock, VL_MLKEM_PUBLIC_BYTES + 32);
    if (!VLEncryptionSeal(&staticAEAD, NULL, NULL, 0, encoded, 2, exchange) ||
        !VLEncryptionSeal(&staticAEAD, NULL, NULL, 0, exchange + VLEncryptionLengthBlock, VL_MLKEM_PUBLIC_BYTES + 32, exchange + VLEncryptionLengthBlock)) goto done;
    encoded[0] = (uint8_t)((paddingLength - VLEncryptionLengthBlock) >> 8);
    encoded[1] = (uint8_t)(paddingLength - VLEncryptionLengthBlock);
    if (!VLEncryptionSeal(&staticAEAD, NULL, NULL, 0, encoded, 2, padding) ||
        !VLEncryptionSeal(&staticAEAD, NULL, NULL, 0, padding + VLEncryptionLengthBlock,
                          paddingLength - VLEncryptionLengthBlock - VLEncryptionTagLength, padding + VLEncryptionLengthBlock)) goto done;
    failure = VLEncryptionFailureIO;
    pieces[0] += prefixLength + VLEncryptionExchangeLength;
    for (size_t i = 0; i < lengthCount; i++) {
        if (pieces[i] && !VLEncryptionLowerWrite(encryption, hello + offset, pieces[i])) goto done;
        offset += pieces[i];
        if (i < gapCount) VLEncryptionSleep(gaps[i]);
    }
    if (!VLEncryptionLowerReadExactly(encryption, reply, sizeof(reply))) goto done;
    failure = VLEncryptionFailureReply;
    if (!VLEncryptionUnseal(&staticAEAD, VLEncryptionMaximumNonce, NULL, 0, reply, sizeof(reply)) ||
        !VLMLKEMDecapsulate(shared, reply, decapsulationKey) ||
        !VLEncryptionAgree(shared + 32, ephemeralPrivate, reply + VL_MLKEM_CIPHER_BYTES)) goto done;
    memcpy(encryption->united, shared, 64);
    memcpy(encryption->united + 64, staticKey, 32);
    failure = VLEncryptionFailureKey;
    if (!VLEncryptionAEADStart(&encryption->sealer, offered, VL_MLKEM_PUBLIC_BYTES + 32, encryption->united, VLEncryptionUnitedLength, client->useAES) ||
        !VLEncryptionAEADStart(&encryption->opener, reply, VL_MLKEM_CIPHER_BYTES + 32, encryption->united, VLEncryptionUnitedLength, client->useAES)) goto done;
    encryption->openerReady = 1;
    failure = VLEncryptionFailureIO;
    if (!VLEncryptionLowerReadExactly(encryption, ticket, sizeof(ticket))) goto done;
    failure = VLEncryptionFailureReply;
    if (!VLEncryptionUnseal(&encryption->opener, NULL, NULL, 0, ticket, sizeof(ticket))) goto done;
    seconds = ((uint32_t)ticket[0] << 8) | ticket[1];
    if (options->resumable && seconds) {
        pthread_mutex_lock(&client->lock);
        client->expires = time(NULL) + (time_t)seconds;
        memcpy(client->sessionKey, shared, 64);
        memcpy(client->ticket, ticket, VLEncryptionTicketLength);
        pthread_mutex_unlock(&client->lock);
    }
    failure = VLEncryptionFailureIO;
    if (!VLEncryptionLowerReadExactly(encryption, lengthBlock, sizeof(lengthBlock))) goto done;
    failure = VLEncryptionFailureReply;
    if (!VLEncryptionUnseal(&encryption->opener, NULL, NULL, 0, lengthBlock, sizeof(lengthBlock))) goto done;
    encryption->peerPadding = ((size_t)lengthBlock[0] << 8) | lengthBlock[1];
    if (encryption->peerPadding < VLEncryptionTagLength) goto done;
    encryption->stage = VLEncryptionStagePadding;
    failure = VLEncryptionFailureKey;
    if (options->mode == VLEncryptionModeRandom) {
        if (!VLEncryptionCTRStart(&encryption->outgoingMask, encryption->united, VLEncryptionUnitedLength, hello) ||
            !VLEncryptionCTRStart(&encryption->incomingMask, encryption->united, VLEncryptionUnitedLength, ticket)) goto done;
        encryption->masked = 1;
        encryption->incomingMaskReady = 1;
        encryption->incomingSkip = encryption->peerPadding;
    }
    failure = VLEncryptionOK;
done:
    VLEncryptionAEADStop(&staticAEAD);
    crypto_wipe(staticKey, sizeof(staticKey));
    crypto_wipe(ephemeralPrivate, sizeof(ephemeralPrivate));
    crypto_wipe(shared, sizeof(shared));
    if (decapsulationKey) crypto_wipe(decapsulationKey, VL_MLKEM_PRIVATE_BYTES);
    free(decapsulationKey);
    free(offered);
    free(hello);
    return failure;
}

static int VLEncryptionMaskOutgoing(VLEncryption *encryption, uint8_t *bytes, size_t length)
{
    while (length) {
        size_t need;
        int valid;
        if (length <= encryption->outgoingSkip) {
            encryption->outgoingSkip -= length;
            return 1;
        }
        bytes += encryption->outgoingSkip;
        length -= encryption->outgoingSkip;
        encryption->outgoingSkip = 0;
        need = VLEncryptionHeaderLength - encryption->outgoingHeaderLength;
        if (length < need) {
            memcpy(encryption->outgoingHeader + encryption->outgoingHeaderLength, bytes, length);
            encryption->outgoingHeaderLength += length;
            return VLEncryptionCTRApply(&encryption->outgoingMask, bytes, bytes, length);
        }
        memcpy(encryption->outgoingHeader + encryption->outgoingHeaderLength, bytes, need);
        encryption->outgoingSkip = VLEncryptionRecordLength(encryption->outgoingHeader, &valid);
        encryption->outgoingHeaderLength = 0;
        if (!VLEncryptionCTRApply(&encryption->outgoingMask, bytes, bytes, need)) return 0;
        bytes += need;
        length -= need;
    }
    return 1;
}

static int VLEncryptionMaskIncoming(VLEncryption *encryption, uint8_t *bytes, size_t length)
{
    while (length) {
        size_t need;
        int valid;
        if (!encryption->incomingMaskReady) {
            size_t take = VLEncryptionIVLength - encryption->serverRandomLength;
            if (take > length) take = length;
            memcpy(encryption->serverRandom + encryption->serverRandomLength, bytes, take);
            encryption->serverRandomLength += take;
            encryption->incomingSkip -= take;
            bytes += take;
            length -= take;
            if (encryption->serverRandomLength < VLEncryptionIVLength) return 1;
            if (!VLEncryptionCTRStart(&encryption->incomingMask, encryption->united, VLEncryptionUnitedLength, encryption->serverRandom)) return 0;
            encryption->incomingMaskReady = 1;
            continue;
        }
        if (length <= encryption->incomingSkip) {
            encryption->incomingSkip -= length;
            return 1;
        }
        bytes += encryption->incomingSkip;
        length -= encryption->incomingSkip;
        encryption->incomingSkip = 0;
        need = VLEncryptionHeaderLength - encryption->incomingHeaderLength;
        if (length < need) {
            if (!VLEncryptionCTRApply(&encryption->incomingMask, bytes, bytes, length)) return 0;
            memcpy(encryption->incomingHeader + encryption->incomingHeaderLength, bytes, length);
            encryption->incomingHeaderLength += length;
            return 1;
        }
        if (!VLEncryptionCTRApply(&encryption->incomingMask, bytes, bytes, need)) return 0;
        memcpy(encryption->incomingHeader + encryption->incomingHeaderLength, bytes, need);
        encryption->incomingSkip = VLEncryptionRecordLength(encryption->incomingHeader, &valid);
        encryption->incomingHeaderLength = 0;
        bytes += need;
        length -= need;
    }
    return 1;
}

VLEncryption *VLEncryptionOpen(VLEncryptionClient *client, const OGCoreStream *lower, VLEncryptionFailure *failure)
{
    VLEncryption *encryption = calloc(1, sizeof(*encryption));
    VLEncryptionFailure result = VLEncryptionFailureKey;
    if (encryption) {
        encryption->client = client;
        encryption->lower = *lower;
        encryption->stage = VLEncryptionStageRecords;
        result = VLEncryptionHandshake(encryption);
    }
    if (failure) *failure = result;
    if (result == VLEncryptionOK) return encryption;
    if (encryption) {
        encryption->lower.close = NULL;
        VLEncryptionClose(encryption);
    }
    return NULL;
}

int VLEncryptionWrite(VLEncryption *encryption, const uint8_t *bytes, size_t length)
{
    size_t records, capacity, produced = 0, offset = 0;
    uint8_t *out;
    int written;
    if (encryption->failed) return 0;
    if (!length) return 1;
    records = (length + VLEncryptionChunk - 1) / VLEncryptionChunk;
    capacity = encryption->preludeLength + length + records * (VLEncryptionHeaderLength + VLEncryptionTagLength);
    out = malloc(capacity);
    if (!out) return 0;
    if (encryption->preludeLength) {
        memcpy(out, encryption->prelude, encryption->preludeLength);
        produced = encryption->preludeLength;
    }
    while (offset < length) {
        size_t chunk = length - offset > VLEncryptionChunk ? VLEncryptionChunk : length - offset;
        uint8_t *record = out + produced;
        int renew = memcmp(encryption->sealer.nonce, VLEncryptionMaximumNonce, 12) == 0;
        record[0] = 23;
        record[1] = 3;
        record[2] = 3;
        record[3] = (uint8_t)((chunk + VLEncryptionTagLength) >> 8);
        record[4] = (uint8_t)(chunk + VLEncryptionTagLength);
        if (!VLEncryptionSeal(&encryption->sealer, NULL, record, VLEncryptionHeaderLength, bytes + offset, chunk, record + VLEncryptionHeaderLength) ||
            (renew && !VLEncryptionAEADStart(&encryption->sealer, record, VLEncryptionHeaderLength + chunk + VLEncryptionTagLength,
                                             encryption->united, VLEncryptionUnitedLength, encryption->client->useAES))) {
            free(out);
            encryption->failed = 1;
            return 0;
        }
        produced += VLEncryptionHeaderLength + chunk + VLEncryptionTagLength;
        offset += chunk;
    }
    written = (!encryption->masked || VLEncryptionMaskOutgoing(encryption, out, produced)) && VLEncryptionLowerWrite(encryption, out, produced);
    free(out);
    if (encryption->preludeLength) {
        free(encryption->prelude);
        encryption->prelude = NULL;
        encryption->preludeLength = 0;
    }
    if (!written) encryption->failed = 1;
    return written;
}

static int VLEncryptionReserve(uint8_t **buffer, size_t *start, size_t *end, size_t *capacity, size_t extra)
{
    size_t used = *end - *start;
    if (*start && *start == *end) *start = *end = 0;
    if (*capacity - *end >= extra) return 1;
    if (*start && *capacity - used >= extra) {
        memmove(*buffer, *buffer + *start, used);
    } else {
        size_t grown = *capacity ? *capacity : 32768;
        uint8_t *replacement;
        while (grown - used < extra) grown *= 2;
        replacement = malloc(grown);
        if (!replacement) return 0;
        if (used) memcpy(replacement, *buffer + *start, used);
        free(*buffer);
        *buffer = replacement;
        *capacity = grown;
    }
    *start = 0;
    *end = used;
    return 1;
}

static void VLEncryptionExpire(VLEncryption *encryption)
{
    VLEncryptionClient *client = encryption->client;
    encryption->stale = 1;
    pthread_mutex_lock(&client->lock);
    if (crypto_verify64(encryption->united, client->sessionKey) == 0) client->expires = 0;
    pthread_mutex_unlock(&client->lock);
}

static int VLEncryptionAdvance(VLEncryption *encryption)
{
    for (;;) {
        uint8_t *raw = encryption->raw + encryption->rawStart;
        size_t available = encryption->rawEnd - encryption->rawStart;
        size_t length;
        int valid, renew;
        if (encryption->stage == VLEncryptionStageRandom) {
            if (available < VLEncryptionIVLength) return 0;
            if (!VLEncryptionAEADStart(&encryption->opener, raw, VLEncryptionIVLength, encryption->united, VLEncryptionUnitedLength, encryption->client->useAES)) return -1;
            encryption->openerReady = 1;
            encryption->rawStart += VLEncryptionIVLength;
            encryption->stage = VLEncryptionStageRecords;
            continue;
        }
        if (encryption->stage == VLEncryptionStagePadding) {
            if (available < encryption->peerPadding) return 0;
            if (!VLEncryptionUnseal(&encryption->opener, NULL, NULL, 0, raw, encryption->peerPadding)) return -1;
            encryption->rawStart += encryption->peerPadding;
            encryption->stage = VLEncryptionStageRecords;
            continue;
        }
        if (available < VLEncryptionHeaderLength) return 0;
        length = VLEncryptionRecordLength(raw, &valid);
        if (!valid) {
            if (encryption->resumed && !encryption->confirmed) VLEncryptionExpire(encryption);
            return -1;
        }
        if (available < VLEncryptionHeaderLength + length) return 0;
        encryption->confirmed = 1;
        renew = memcmp(encryption->opener.nonce, VLEncryptionMaximumNonce, 12) == 0;
        if (renew) {
            VLEncryptionAEAD next;
            memset(&next, 0, sizeof(next));
            if (!VLEncryptionAEADStart(&next, raw, VLEncryptionHeaderLength + length, encryption->united, VLEncryptionUnitedLength, encryption->client->useAES)) return -1;
            valid = VLEncryptionUnseal(&encryption->opener, NULL, raw, VLEncryptionHeaderLength, raw + VLEncryptionHeaderLength, length);
            VLEncryptionAEADStop(&encryption->opener);
            encryption->opener = next;
        } else {
            valid = VLEncryptionUnseal(&encryption->opener, NULL, raw, VLEncryptionHeaderLength, raw + VLEncryptionHeaderLength, length);
        }
        if (!valid) return -1;
        length -= VLEncryptionTagLength;
        if (!VLEncryptionReserve(&encryption->plain, &encryption->plainStart, &encryption->plainEnd, &encryption->plainCapacity, length)) return -1;
        memcpy(encryption->plain + encryption->plainEnd, raw + VLEncryptionHeaderLength, length);
        encryption->plainEnd += length;
        encryption->rawStart += VLEncryptionHeaderLength + length + VLEncryptionTagLength;
        return 1;
    }
}

static ssize_t VLEncryptionTake(uint8_t *buffer, size_t *start, size_t end, uint8_t *bytes, size_t capacity)
{
    size_t count = end - *start;
    if (count > capacity) count = capacity;
    memcpy(bytes, buffer + *start, count);
    *start += count;
    return (ssize_t)count;
}

ssize_t VLEncryptionRead(VLEncryption *encryption, uint8_t *bytes, size_t capacity)
{
    int filled = 0;
    if (!capacity) return OGCoreStreamAgain;
    for (;;) {
        ssize_t received;
        int advanced;
        if (encryption->plainEnd > encryption->plainStart)
            return VLEncryptionTake(encryption->plain, &encryption->plainStart, encryption->plainEnd, bytes, capacity);
        if (encryption->failed) return -1;
        if (encryption->passThrough) {
            if (encryption->rawEnd > encryption->rawStart)
                return VLEncryptionTake(encryption->raw, &encryption->rawStart, encryption->rawEnd, bytes, capacity);
            received = encryption->lower.read(encryption->lower.context, bytes, capacity);
            if (received > 0 && encryption->masked && !VLEncryptionMaskIncoming(encryption, bytes, (size_t)received)) {
                encryption->failed = 1;
                return -1;
            }
            return received;
        }
        advanced = VLEncryptionAdvance(encryption);
        if (advanced < 0) {
            encryption->failed = 1;
            return -1;
        }
        if (advanced > 0) continue;
        if (filled) return OGCoreStreamAgain;
        if (!VLEncryptionReserve(&encryption->raw, &encryption->rawStart, &encryption->rawEnd, &encryption->rawCapacity, VLEncryptionReadChunk)) {
            encryption->failed = 1;
            return -1;
        }
        received = encryption->lower.read(encryption->lower.context, encryption->raw + encryption->rawEnd, VLEncryptionReadChunk);
        if (received <= 0) return received;
        if (encryption->masked && !VLEncryptionMaskIncoming(encryption, encryption->raw + encryption->rawEnd, (size_t)received)) {
            encryption->failed = 1;
            return -1;
        }
        encryption->rawEnd += (size_t)received;
        filled = 1;
    }
}

int VLEncryptionPending(const VLEncryption *encryption)
{
    size_t available = encryption->rawEnd - encryption->rawStart;
    const uint8_t *raw = encryption->raw + encryption->rawStart;
    int valid;
    if (encryption->plainEnd > encryption->plainStart) return 1;
    if (encryption->passThrough) return available > 0;
    if (encryption->stage == VLEncryptionStageRandom) return available >= VLEncryptionIVLength;
    if (encryption->stage == VLEncryptionStagePadding) return available >= encryption->peerPadding;
    if (available < VLEncryptionHeaderLength) return 0;
    return available >= VLEncryptionHeaderLength + VLEncryptionRecordLength(raw, &valid) || !valid;
}

int VLEncryptionResumed(const VLEncryption *encryption)
{
    return encryption->resumed;
}

int VLEncryptionStale(const VLEncryption *encryption)
{
    return encryption->stale;
}

void VLEncryptionPassThrough(VLEncryption *encryption)
{
    encryption->passThrough = 1;
}

void VLEncryptionClose(VLEncryption *encryption)
{
    if (!encryption) return;
    VLEncryptionAEADStop(&encryption->sealer);
    VLEncryptionAEADStop(&encryption->opener);
    VLEncryptionCTRStop(&encryption->outgoingMask);
    VLEncryptionCTRStop(&encryption->incomingMask);
    if (encryption->lower.close) encryption->lower.close(encryption->lower.context);
    free(encryption->prelude);
    free(encryption->raw);
    if (encryption->plain) crypto_wipe(encryption->plain, encryption->plainCapacity);
    free(encryption->plain);
    crypto_wipe(encryption, sizeof(*encryption));
    free(encryption);
}
