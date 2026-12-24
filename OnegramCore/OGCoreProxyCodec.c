#include "OGCoreProxyCodec.h"
#include "monocypher.h"
#include "VLESSEncoding.h"

#include <arpa/inet.h>
#include <openssl/aes.h>
#include <openssl/evp.h>
#include <openssl/hmac.h>
#include <openssl/md5.h>
#include <openssl/sha.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <time.h>

enum {
    OGShadowsocksChunkLimit = 0x3fff,
    OGShadowsocks2022ChunkLimit = 0xffff,
    OGShadowsocksPaddingLimit = 900,
    OGVMessChunkLimit = 8000,
    OGProxyTagSize = 16
};

typedef struct {
    int kind;
    uint8_t key[32];
    size_t keyLength;
    size_t nonceSize;
} OGProxyAEAD;

enum {
    OGProxyAEADAESGCM = 1,
    OGProxyAEADChaCha,
    OGProxyAEADXChaCha
};

typedef struct {
    uint64_t state[25];
    uint8_t block[168];
    size_t offset;
} OGShake128;

enum {
    OGShadowsocksKeyLimit = 8
};

typedef struct {
    int is2022;
    size_t keyLength;
    size_t count;
    uint8_t keys[OGShadowsocksKeyLimit][32];
    uint8_t keyHashes[OGShadowsocksKeyLimit][16];
} OGShadowsocksKeys;

struct OGShadowsocksPacketSession {
    OGProxyCodecOptions options;
    OGShadowsocksKeys keys;
    uint8_t sessionID[8];
    uint64_t packetID;
    uint8_t serverSessionID[8];
    int hasServerSession;
    OGProxyAEAD sendAEAD;
    OGProxyAEAD receiveAEAD;
};

struct OGProxyCodec {
    OGProxyCodecOptions options;
    int datagram;
    char host[256];
    uint16_t port;
    int headerSent;
    int headerReceived;
    int ended;
    OGProxyBuffer input;
    OGProxyBuffer pending;
    OGProxyAEAD sendAEAD;
    OGProxyAEAD receiveAEAD;
    uint8_t sendNonce[24];
    uint8_t receiveNonce[24];
    uint16_t sendCounter;
    uint16_t receiveCounter;
    uint8_t requestKey[16];
    uint8_t requestIV[16];
    uint8_t responseKey[16];
    uint8_t responseIV[16];
    uint8_t responseHeader;
    OGShake128 sendShake;
    OGShake128 receiveShake;
    OGShadowsocksKeys ssKeys;
    uint8_t requestSalt[32];
    int ssStage;
    size_t firstPayloadLength;
    int hasChunkSize;
    size_t chunkSize;
    size_t chunkPadding;
};

static void OGProxyRandom(uint8_t *bytes, size_t length)
{
    while (length) {
        uint32_t value = arc4random();
        size_t chunk = length < 4 ? length : 4;
        memcpy(bytes, &value, chunk);
        bytes += chunk;
        length -= chunk;
    }
}

int OGProxyBufferAppend(OGProxyBuffer *buffer, const uint8_t *bytes, size_t length)
{
    if (!length) return 1;
    if (buffer->length + length > buffer->capacity) {
        size_t capacity = buffer->capacity ? buffer->capacity : 4096;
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

void OGProxyBufferConsume(OGProxyBuffer *buffer, size_t length)
{
    if (length >= buffer->length) {
        buffer->length = 0;
        return;
    }
    memmove(buffer->data, buffer->data + length, buffer->length - length);
    buffer->length -= length;
}

void OGProxyBufferFree(OGProxyBuffer *buffer)
{
    free(buffer->data);
    memset(buffer, 0, sizeof(*buffer));
}

static int OGProxyAESGCM(int encrypt, const uint8_t *key, size_t keyLength, const uint8_t *nonce,
                         const uint8_t *aad, size_t aadLength, const uint8_t *input, size_t length, uint8_t *output)
{
    EVP_CIPHER_CTX *context = EVP_CIPHER_CTX_new();
    const EVP_CIPHER *cipher = keyLength == 16 ? EVP_aes_128_gcm() : EVP_aes_256_gcm();
    int outLength = 0, ok = 0;
    size_t bodyLength = encrypt ? length : length - OGProxyTagSize;
    if (!context || (!encrypt && length < OGProxyTagSize)) {
        EVP_CIPHER_CTX_free(context);
        return 0;
    }
    if (EVP_CipherInit_ex(context, cipher, NULL, NULL, NULL, encrypt) == 1 &&
        EVP_CIPHER_CTX_ctrl(context, EVP_CTRL_GCM_SET_IVLEN, 12, NULL) == 1 &&
        EVP_CipherInit_ex(context, NULL, NULL, key, nonce, encrypt) == 1 &&
        (!aadLength || EVP_CipherUpdate(context, NULL, &outLength, aad, (int)aadLength) == 1) &&
        (!bodyLength || EVP_CipherUpdate(context, output, &outLength, input, (int)bodyLength) == 1)) {
        if (encrypt) {
            ok = EVP_CipherFinal_ex(context, output + bodyLength, &outLength) == 1 &&
                EVP_CIPHER_CTX_ctrl(context, EVP_CTRL_GCM_GET_TAG, OGProxyTagSize, output + bodyLength) == 1;
        } else {
            ok = EVP_CIPHER_CTX_ctrl(context, EVP_CTRL_GCM_SET_TAG, OGProxyTagSize, (void *)(input + bodyLength)) == 1 &&
                EVP_CipherFinal_ex(context, output + bodyLength, &outLength) == 1;
        }
    }
    EVP_CIPHER_CTX_free(context);
    return ok;
}

static int OGProxyAEADSeal(const OGProxyAEAD *aead, const uint8_t *nonce, const uint8_t *aad, size_t aadLength,
                           const uint8_t *plain, size_t length, uint8_t *out)
{
    crypto_aead_ctx context;
    if (aead->kind == OGProxyAEADAESGCM) return OGProxyAESGCM(1, aead->key, aead->keyLength, nonce, aad, aadLength, plain, length, out);
    if (aead->kind == OGProxyAEADXChaCha) crypto_aead_init_x(&context, aead->key, nonce);
    else crypto_aead_init_ietf(&context, aead->key, nonce);
    crypto_aead_write(&context, out, out + length, aad, aadLength, plain, length);
    crypto_wipe(&context, sizeof(context));
    return 1;
}

static int OGProxyAEADOpen(const OGProxyAEAD *aead, const uint8_t *nonce, const uint8_t *aad, size_t aadLength,
                           const uint8_t *sealed, size_t length, uint8_t *out)
{
    crypto_aead_ctx context;
    int result;
    if (length < OGProxyTagSize) return 0;
    if (aead->kind == OGProxyAEADAESGCM) return OGProxyAESGCM(0, aead->key, aead->keyLength, nonce, aad, aadLength, sealed, length, out);
    if (aead->kind == OGProxyAEADXChaCha) crypto_aead_init_x(&context, aead->key, nonce);
    else crypto_aead_init_ietf(&context, aead->key, nonce);
    result = crypto_aead_read(&context, out, sealed + length - OGProxyTagSize, aad, aadLength, sealed, length - OGProxyTagSize);
    crypto_wipe(&context, sizeof(context));
    return result == 0;
}

static void OGProxyIncrementLittleEndian(uint8_t *nonce, size_t length)
{
    for (size_t i = 0; i < length; i++) {
        if (++nonce[i]) break;
    }
}

static const uint64_t OGKeccakRoundConstants[24] = {
    0x0000000000000001ULL, 0x0000000000008082ULL, 0x800000000000808aULL, 0x8000000080008000ULL,
    0x000000000000808bULL, 0x0000000080000001ULL, 0x8000000080008081ULL, 0x8000000000008009ULL,
    0x000000000000008aULL, 0x0000000000000088ULL, 0x0000000080008009ULL, 0x000000008000000aULL,
    0x000000008000808bULL, 0x800000000000008bULL, 0x8000000000008089ULL, 0x8000000000008003ULL,
    0x8000000000008002ULL, 0x8000000000000080ULL, 0x000000000000800aULL, 0x800000008000000aULL,
    0x8000000080008081ULL, 0x8000000000008080ULL, 0x0000000080000001ULL, 0x8000000080008008ULL
};

static const unsigned OGKeccakRotations[24] = {1, 3, 6, 10, 15, 21, 28, 36, 45, 55, 2, 14, 27, 41, 56, 8, 25, 43, 62, 18, 39, 61, 20, 44};
static const unsigned OGKeccakLanes[24] = {10, 7, 11, 17, 18, 3, 5, 16, 8, 21, 24, 4, 15, 23, 19, 13, 12, 2, 20, 14, 22, 9, 6, 1};

static uint64_t OGRotate(uint64_t value, unsigned shift)
{
    return (value << shift) | (value >> (64 - shift));
}

static void OGKeccakPermute(uint64_t state[25])
{
    for (int round = 0; round < 24; round++) {
        uint64_t columns[5], temporary;
        for (int x = 0; x < 5; x++) columns[x] = state[x] ^ state[x + 5] ^ state[x + 10] ^ state[x + 15] ^ state[x + 20];
        for (int x = 0; x < 5; x++) {
            uint64_t d = columns[(x + 4) % 5] ^ OGRotate(columns[(x + 1) % 5], 1);
            for (int y = 0; y < 25; y += 5) state[y + x] ^= d;
        }
        temporary = state[1];
        for (int i = 0; i < 24; i++) {
            unsigned lane = OGKeccakLanes[i];
            uint64_t next = state[lane];
            state[lane] = OGRotate(temporary, OGKeccakRotations[i]);
            temporary = next;
        }
        for (int y = 0; y < 25; y += 5) {
            uint64_t row[5];
            for (int x = 0; x < 5; x++) row[x] = state[y + x];
            for (int x = 0; x < 5; x++) state[y + x] = row[x] ^ ((~row[(x + 1) % 5]) & row[(x + 2) % 5]);
        }
        state[0] ^= OGKeccakRoundConstants[round];
    }
}

static void OGShakeSqueezeBlock(OGShake128 *shake)
{
    for (int i = 0; i < 21; i++) {
        uint64_t lane = shake->state[i];
        for (int b = 0; b < 8; b++) shake->block[i * 8 + b] = (uint8_t)(lane >> (8 * b));
    }
    shake->offset = 0;
}

static void OGShakeInit(OGShake128 *shake, const uint8_t *input, size_t length)
{
    uint8_t block[168];
    memset(shake, 0, sizeof(*shake));
    while (length >= sizeof(block)) {
        for (int i = 0; i < 21; i++) {
            uint64_t lane = 0;
            for (int b = 7; b >= 0; b--) lane = (lane << 8) | input[i * 8 + b];
            shake->state[i] ^= lane;
        }
        OGKeccakPermute(shake->state);
        input += sizeof(block);
        length -= sizeof(block);
    }
    memset(block, 0, sizeof(block));
    memcpy(block, input, length);
    block[length] ^= 0x1f;
    block[sizeof(block) - 1] ^= 0x80;
    for (int i = 0; i < 21; i++) {
        uint64_t lane = 0;
        for (int b = 7; b >= 0; b--) lane = (lane << 8) | block[i * 8 + b];
        shake->state[i] ^= lane;
    }
    OGKeccakPermute(shake->state);
    OGShakeSqueezeBlock(shake);
}

static uint16_t OGShakeNext(OGShake128 *shake)
{
    uint8_t bytes[2];
    for (int i = 0; i < 2; i++) {
        if (shake->offset == sizeof(shake->block)) {
            OGKeccakPermute(shake->state);
            OGShakeSqueezeBlock(shake);
        }
        bytes[i] = shake->block[shake->offset++];
    }
    return (uint16_t)((bytes[0] << 8) | bytes[1]);
}

static uint32_t OGCRC32(const uint8_t *bytes, size_t length)
{
    uint32_t crc = 0xffffffffu;
    for (size_t i = 0; i < length; i++) {
        crc ^= bytes[i];
        for (int bit = 0; bit < 8; bit++) crc = (crc >> 1) ^ (0xedb88320u & (0u - (crc & 1)));
    }
    return ~crc;
}

static uint32_t OGFNV1a(const uint8_t *bytes, size_t length)
{
    uint32_t hash = 0x811c9dc5u;
    for (size_t i = 0; i < length; i++) {
        hash ^= bytes[i];
        hash *= 0x01000193u;
    }
    return hash;
}

static void OGVMessKDFHash(int level, const uint8_t *const *path, const size_t *pathLengths,
                           const uint8_t *data, size_t length, uint8_t out[32])
{
    static const char root[] = "VMess AEAD KDF";
    uint8_t pad[64];
    uint8_t inner[32];
    uint8_t *buffer;
    if (level == 0) {
        unsigned int written = 32;
        HMAC(EVP_sha256(), root, (int)(sizeof(root) - 1), data, length, out, &written);
        return;
    }
    buffer = malloc(64 + (length > 32 ? length : 32));
    if (!buffer) {
        memset(out, 0, 32);
        return;
    }
    memset(pad, 0, sizeof(pad));
    memcpy(pad, path[level - 1], pathLengths[level - 1]);
    for (int i = 0; i < 64; i++) buffer[i] = pad[i] ^ 0x36;
    memcpy(buffer + 64, data, length);
    OGVMessKDFHash(level - 1, path, pathLengths, buffer, 64 + length, inner);
    for (int i = 0; i < 64; i++) buffer[i] = pad[i] ^ 0x5c;
    memcpy(buffer + 64, inner, 32);
    OGVMessKDFHash(level - 1, path, pathLengths, buffer, 64 + 32, out);
    free(buffer);
}

static void OGVMessKDF(const uint8_t *key, size_t keyLength, uint8_t out[32], const char *first,
                       const uint8_t *second, size_t secondLength, const uint8_t *third, size_t thirdLength)
{
    const uint8_t *path[3];
    size_t lengths[3];
    int count = 0;
    path[count] = (const uint8_t *)first;
    lengths[count++] = strlen(first);
    if (second) {
        path[count] = second;
        lengths[count++] = secondLength;
    }
    if (third) {
        path[count] = third;
        lengths[count++] = thirdLength;
    }
    OGVMessKDFHash(count, path, lengths, key, keyLength, out);
}

size_t OGProxyWriteAddress(uint8_t *out, size_t capacity, const char *host, uint16_t port, int portFirst,
                           uint8_t ipv4Type, uint8_t domainType, uint8_t ipv6Type)
{
    uint8_t address[16];
    size_t offset = 0;
    size_t hostLength = strlen(host);
    if (capacity < 3 + 16 + 256) return 0;
    if (portFirst) {
        out[offset++] = (uint8_t)(port >> 8);
        out[offset++] = (uint8_t)port;
    }
    if (inet_pton(AF_INET, host, address) == 1) {
        out[offset++] = ipv4Type;
        memcpy(out + offset, address, 4);
        offset += 4;
    } else if (inet_pton(AF_INET6, host, address) == 1) {
        out[offset++] = ipv6Type;
        memcpy(out + offset, address, 16);
        offset += 16;
    } else {
        if (!hostLength || hostLength > 255) return 0;
        out[offset++] = domainType;
        out[offset++] = (uint8_t)hostLength;
        memcpy(out + offset, host, hostLength);
        offset += hostLength;
    }
    if (!portFirst) {
        out[offset++] = (uint8_t)(port >> 8);
        out[offset++] = (uint8_t)port;
    }
    return offset;
}

static size_t OGProxyReadSOCKSAddress(const uint8_t *bytes, size_t length, char *host, size_t hostCapacity, uint16_t *port)
{
    size_t offset;
    if (length < 1) return 0;
    if (bytes[0] == 1) {
        if (length < 7) return 0;
        if (host) inet_ntop(AF_INET, bytes + 1, host, (socklen_t)hostCapacity);
        offset = 5;
    } else if (bytes[0] == 4) {
        if (length < 19) return 0;
        if (host) inet_ntop(AF_INET6, bytes + 1, host, (socklen_t)hostCapacity);
        offset = 17;
    } else if (bytes[0] == 3) {
        if (length < 2 || length < (size_t)bytes[1] + 4) return 0;
        if (host && hostCapacity > bytes[1]) {
            memcpy(host, bytes + 2, bytes[1]);
            host[bytes[1]] = 0;
        }
        offset = 2 + bytes[1];
    } else {
        return (size_t)-1;
    }
    if (port) *port = (uint16_t)((bytes[offset] << 8) | bytes[offset + 1]);
    return offset + 2;
}

int OGShadowsocksMethodFromName(const char *name, OGShadowsocksMethod *method)
{
    if (!strcasecmp(name, "aes-128-gcm")) *method = OGShadowsocksAES128GCM;
    else if (!strcasecmp(name, "aes-256-gcm")) *method = OGShadowsocksAES256GCM;
    else if (!strcasecmp(name, "chacha20-ietf-poly1305") || !strcasecmp(name, "chacha20-poly1305")) *method = OGShadowsocksChaCha20Poly1305;
    else if (!strcasecmp(name, "xchacha20-ietf-poly1305") || !strcasecmp(name, "xchacha20-poly1305")) *method = OGShadowsocksXChaCha20Poly1305;
    else if (!strcasecmp(name, "2022-blake3-aes-128-gcm")) *method = OGShadowsocks2022AES128GCM;
    else if (!strcasecmp(name, "2022-blake3-aes-256-gcm")) *method = OGShadowsocks2022AES256GCM;
    else if (!strcasecmp(name, "2022-blake3-chacha20-poly1305")) *method = OGShadowsocks2022ChaCha20Poly1305;
    else return 0;
    return 1;
}

static size_t OGShadowsocksKeyLength(OGShadowsocksMethod method)
{
    return method == OGShadowsocksAES128GCM || method == OGShadowsocks2022AES128GCM ? 16 : 32;
}

static int OGShadowsocksIs2022(OGShadowsocksMethod method)
{
    return method == OGShadowsocks2022AES128GCM || method == OGShadowsocks2022AES256GCM || method == OGShadowsocks2022ChaCha20Poly1305;
}

enum {
    OGBlake3ChunkStart = 1,
    OGBlake3ChunkEnd = 2,
    OGBlake3Root = 8,
    OGBlake3DeriveKeyContext = 32,
    OGBlake3DeriveKeyMaterial = 64
};

static const uint32_t OGBlake3IV[8] = {
    0x6a09e667u, 0xbb67ae85u, 0x3c6ef372u, 0xa54ff53au, 0x510e527fu, 0x9b05688cu, 0x1f83d9abu, 0x5be0cd19u
};

static const uint8_t OGBlake3Permutation[16] = {2, 6, 3, 10, 7, 0, 4, 13, 1, 11, 12, 5, 9, 14, 15, 8};

static uint32_t OGRotateRight32(uint32_t value, unsigned shift)
{
    return (value >> shift) | (value << (32 - shift));
}

static void OGBlake3Mix(uint32_t *state, int a, int b, int c, int d, uint32_t x, uint32_t y)
{
    state[a] = state[a] + state[b] + x;
    state[d] = OGRotateRight32(state[d] ^ state[a], 16);
    state[c] = state[c] + state[d];
    state[b] = OGRotateRight32(state[b] ^ state[c], 12);
    state[a] = state[a] + state[b] + y;
    state[d] = OGRotateRight32(state[d] ^ state[a], 8);
    state[c] = state[c] + state[d];
    state[b] = OGRotateRight32(state[b] ^ state[c], 7);
}

static void OGBlake3Compress(const uint32_t chaining[8], const uint8_t block[64], uint32_t blockLength, uint32_t flags, uint32_t out[16])
{
    uint32_t message[16], permuted[16], state[16];
    for (int i = 0; i < 16; i++)
        message[i] = (uint32_t)block[4 * i] | ((uint32_t)block[4 * i + 1] << 8) | ((uint32_t)block[4 * i + 2] << 16) | ((uint32_t)block[4 * i + 3] << 24);
    memcpy(state, chaining, 32);
    memcpy(state + 8, OGBlake3IV, 16);
    state[12] = 0;
    state[13] = 0;
    state[14] = blockLength;
    state[15] = flags;
    for (int round = 0; round < 7; round++) {
        OGBlake3Mix(state, 0, 4, 8, 12, message[0], message[1]);
        OGBlake3Mix(state, 1, 5, 9, 13, message[2], message[3]);
        OGBlake3Mix(state, 2, 6, 10, 14, message[4], message[5]);
        OGBlake3Mix(state, 3, 7, 11, 15, message[6], message[7]);
        OGBlake3Mix(state, 0, 5, 10, 15, message[8], message[9]);
        OGBlake3Mix(state, 1, 6, 11, 12, message[10], message[11]);
        OGBlake3Mix(state, 2, 7, 8, 13, message[12], message[13]);
        OGBlake3Mix(state, 3, 4, 9, 14, message[14], message[15]);
        for (int i = 0; i < 16; i++) permuted[i] = message[OGBlake3Permutation[i]];
        memcpy(message, permuted, sizeof(message));
    }
    for (int i = 0; i < 8; i++) {
        out[i] = state[i] ^ state[i + 8];
        out[i + 8] = state[i + 8] ^ chaining[i];
    }
}

static void OGBlake3(const uint32_t key[8], uint32_t flags, const uint8_t *input, size_t length, uint8_t *output, size_t outputLength)
{
    uint32_t chaining[8], out[16];
    size_t offset = 0;
    memcpy(chaining, key, sizeof(chaining));
    for (;;) {
        uint8_t block[64];
        size_t blockLength = length - offset > 64 ? 64 : length - offset;
        uint32_t blockFlags = flags | (offset == 0 ? OGBlake3ChunkStart : 0);
        memset(block, 0, sizeof(block));
        memcpy(block, input + offset, blockLength);
        if (offset + blockLength >= length) {
            OGBlake3Compress(chaining, block, (uint32_t)blockLength, blockFlags | OGBlake3ChunkEnd | OGBlake3Root, out);
            for (size_t i = 0; i < outputLength; i++) output[i] = (uint8_t)(out[i / 4] >> (8 * (i % 4)));
            return;
        }
        OGBlake3Compress(chaining, block, 64, blockFlags, out);
        memcpy(chaining, out, sizeof(chaining));
        offset += 64;
    }
}

static void OGBlake3DeriveKey(const char *context, const uint8_t *material, size_t length, uint8_t *output, size_t outputLength)
{
    uint8_t contextKey[32];
    uint32_t key[8];
    OGBlake3(OGBlake3IV, OGBlake3DeriveKeyContext, (const uint8_t *)context, strlen(context), contextKey, sizeof(contextKey));
    for (int i = 0; i < 8; i++)
        key[i] = (uint32_t)contextKey[4 * i] | ((uint32_t)contextKey[4 * i + 1] << 8) | ((uint32_t)contextKey[4 * i + 2] << 16) | ((uint32_t)contextKey[4 * i + 3] << 24);
    OGBlake3(key, OGBlake3DeriveKeyMaterial, material, length, output, outputLength);
}

static void OGShadowsocksDeriveLegacyKey(const char *password, size_t keyLength, uint8_t *key)
{
    uint8_t digest[16];
    size_t length = 0;
    size_t passwordLength = strlen(password);
    MD5((const unsigned char *)password, passwordLength, digest);
    while (1) {
        size_t chunk = keyLength - length < 16 ? keyLength - length : 16;
        uint8_t *buffer;
        memcpy(key + length, digest, chunk);
        length += chunk;
        if (length >= keyLength) break;
        buffer = malloc(16 + passwordLength);
        if (!buffer) break;
        memcpy(buffer, digest, 16);
        memcpy(buffer + 16, password, passwordLength);
        MD5(buffer, 16 + passwordLength, digest);
        free(buffer);
    }
}

static int OGShadowsocksLoadKeys(const OGProxyCodecOptions *options, OGShadowsocksKeys *keys)
{
    const char *cursor = options->password;
    memset(keys, 0, sizeof(*keys));
    keys->keyLength = OGShadowsocksKeyLength(options->method);
    keys->is2022 = OGShadowsocksIs2022(options->method);
    if (!keys->is2022) {
        OGShadowsocksDeriveLegacyKey(options->password, keys->keyLength, keys->keys[0]);
        keys->count = 1;
        return 1;
    }
    while (*cursor) {
        const char *end = strchr(cursor, ':');
        size_t length = end ? (size_t)(end - cursor) : strlen(cursor);
        uint8_t decoded[96];
        size_t decodedLength = 0;
        if (!length || keys->count == OGShadowsocksKeyLimit ||
            !VLDecodeBase64Bytes(cursor, length, decoded, sizeof(decoded), &decodedLength) || decodedLength < keys->keyLength) return 0;
        if (decodedLength > keys->keyLength) {
            uint8_t digest[32];
            SHA256(decoded, decodedLength, digest);
            memcpy(keys->keys[keys->count], digest, keys->keyLength);
        } else {
            memcpy(keys->keys[keys->count], decoded, keys->keyLength);
        }
        OGBlake3(OGBlake3IV, 0, keys->keys[keys->count], keys->keyLength, keys->keyHashes[keys->count], 16);
        keys->count++;
        cursor += length;
        if (*cursor == ':') cursor++;
        else break;
    }
    if (!keys->count || (keys->count > 1 && options->method == OGShadowsocks2022ChaCha20Poly1305)) return 0;
    return 1;
}

int OGShadowsocksValidateOptions(const OGProxyCodecOptions *options)
{
    OGShadowsocksKeys keys;
    int valid = OGShadowsocksLoadKeys(options, &keys);
    crypto_wipe(&keys, sizeof(keys));
    return valid;
}

static void OGHKDFSHA1(const uint8_t *secret, size_t secretLength, const uint8_t *salt, size_t saltLength, uint8_t *out, size_t length)
{
    static const char info[] = "ss-subkey";
    uint8_t prk[20], block[20];
    unsigned int written = 20;
    size_t produced = 0;
    uint8_t counter = 1;
    HMAC(EVP_sha1(), salt, (int)saltLength, secret, secretLength, prk, &written);
    while (produced < length) {
        uint8_t input[20 + sizeof(info) + 1];
        size_t inputLength = 0;
        size_t chunk;
        if (counter > 1) {
            memcpy(input, block, 20);
            inputLength = 20;
        }
        memcpy(input + inputLength, info, sizeof(info) - 1);
        inputLength += sizeof(info) - 1;
        input[inputLength++] = counter++;
        written = 20;
        HMAC(EVP_sha1(), prk, 20, input, inputLength, block, &written);
        chunk = length - produced < 20 ? length - produced : 20;
        memcpy(out + produced, block, chunk);
        produced += chunk;
    }
}

static void OGShadowsocksAEAD(OGShadowsocksMethod method, const OGShadowsocksKeys *keys, const uint8_t *salt, size_t saltLength, OGProxyAEAD *aead)
{
    memset(aead, 0, sizeof(*aead));
    aead->kind = method == OGShadowsocksXChaCha20Poly1305 ? OGProxyAEADXChaCha :
        method == OGShadowsocksChaCha20Poly1305 || method == OGShadowsocks2022ChaCha20Poly1305 ? OGProxyAEADChaCha : OGProxyAEADAESGCM;
    aead->keyLength = keys->keyLength;
    aead->nonceSize = aead->kind == OGProxyAEADXChaCha ? 24 : 12;
    if (keys->is2022) {
        uint8_t material[64];
        memcpy(material, keys->keys[keys->count - 1], keys->keyLength);
        memcpy(material + keys->keyLength, salt, saltLength);
        OGBlake3DeriveKey("shadowsocks 2022 session subkey", material, keys->keyLength + saltLength, aead->key, keys->keyLength);
    } else {
        OGHKDFSHA1(keys->keys[0], keys->keyLength, salt, saltLength, aead->key, keys->keyLength);
    }
}

static void OGAESBlock(int encrypt, const uint8_t *key, size_t keyLength, const uint8_t input[16], uint8_t output[16])
{
    AES_KEY schedule;
    if (encrypt) {
        AES_set_encrypt_key(key, (int)keyLength * 8, &schedule);
        AES_encrypt(input, output, &schedule);
    } else {
        AES_set_decrypt_key(key, (int)keyLength * 8, &schedule);
        AES_decrypt(input, output, &schedule);
    }
}

static uint64_t OGReadBigEndian64(const uint8_t *bytes)
{
    uint64_t value = 0;
    for (int i = 0; i < 8; i++) value = (value << 8) | bytes[i];
    return value;
}

static void OGWriteBigEndian64(uint8_t *bytes, uint64_t value)
{
    for (int i = 0; i < 8; i++) bytes[i] = (uint8_t)(value >> (56 - 8 * i));
}

static int OGShadowsocksTimestampValid(uint64_t timestamp)
{
    uint64_t now = (uint64_t)time(NULL);
    return (now > timestamp ? now - timestamp : timestamp - now) <= 30;
}

static int OGShadowsocksSealPiece(OGProxyCodec *codec, const uint8_t *bytes, size_t length, OGProxyBuffer *out)
{
    uint8_t *sealed = malloc(length + OGProxyTagSize);
    int ok = sealed && OGProxyAEADSeal(&codec->sendAEAD, codec->sendNonce, NULL, 0, bytes, length, sealed) &&
        OGProxyBufferAppend(out, sealed, length + OGProxyTagSize);
    OGProxyIncrementLittleEndian(codec->sendNonce, codec->sendAEAD.nonceSize);
    free(sealed);
    return ok;
}

static int OGShadowsocksOpenPiece(OGProxyCodec *codec, const uint8_t *sealed, size_t length, uint8_t *plain)
{
    int ok = OGProxyAEADOpen(&codec->receiveAEAD, codec->receiveNonce, NULL, 0, sealed, length, plain);
    OGProxyIncrementLittleEndian(codec->receiveNonce, codec->receiveAEAD.nonceSize);
    return ok;
}

static int OGShadowsocksSealChunk(OGProxyCodec *codec, const uint8_t *bytes, size_t length, OGProxyBuffer *out)
{
    uint8_t lengthBytes[2] = {(uint8_t)(length >> 8), (uint8_t)length};
    return OGShadowsocksSealPiece(codec, lengthBytes, 2, out) && OGShadowsocksSealPiece(codec, bytes, length, out);
}

static int OGShadowsocksWriteHeader(OGProxyCodec *codec, const uint8_t **bytes, size_t *length, OGProxyBuffer *out)
{
    OGShadowsocksKeys *keys = &codec->ssKeys;
    uint8_t address[300], fixed[11], *variable;
    size_t addressLength = OGProxyWriteAddress(address, sizeof(address), codec->host, codec->port, 0, 1, 3, 4);
    size_t padding, payload, variableLength;
    int ok;
    if (!addressLength) return 0;
    OGProxyRandom(codec->requestSalt, keys->keyLength);
    OGShadowsocksAEAD(codec->options.method, keys, codec->requestSalt, keys->keyLength, &codec->sendAEAD);
    if (!OGProxyBufferAppend(out, codec->requestSalt, keys->keyLength)) return 0;
    if (!keys->is2022) return OGShadowsocksSealChunk(codec, address, addressLength, out);
    for (size_t i = 0; i + 1 < keys->count; i++) {
        uint8_t material[64], subkey[32], identity[16];
        memcpy(material, keys->keys[i], keys->keyLength);
        memcpy(material + keys->keyLength, codec->requestSalt, keys->keyLength);
        OGBlake3DeriveKey("shadowsocks 2022 identity subkey", material, 2 * keys->keyLength, subkey, keys->keyLength);
        OGAESBlock(1, subkey, keys->keyLength, keys->keyHashes[i + 1], identity);
        if (!OGProxyBufferAppend(out, identity, sizeof(identity))) return 0;
    }
    padding = *length < OGShadowsocksPaddingLimit ? 1 + arc4random() % OGShadowsocksPaddingLimit : 0;
    payload = *length;
    if (payload > OGShadowsocksChunkLimit - addressLength - 2 - padding) payload = OGShadowsocksChunkLimit - addressLength - 2 - padding;
    variableLength = addressLength + 2 + padding + payload;
    variable = malloc(variableLength);
    if (!variable) return 0;
    fixed[0] = 0;
    OGWriteBigEndian64(fixed + 1, (uint64_t)time(NULL));
    fixed[9] = (uint8_t)(variableLength >> 8);
    fixed[10] = (uint8_t)variableLength;
    memcpy(variable, address, addressLength);
    variable[addressLength] = (uint8_t)(padding >> 8);
    variable[addressLength + 1] = (uint8_t)padding;
    OGProxyRandom(variable + addressLength + 2, padding);
    if (payload) {
        memcpy(variable + addressLength + 2 + padding, *bytes, payload);
        *bytes += payload;
        *length -= payload;
    }
    ok = OGShadowsocksSealPiece(codec, fixed, sizeof(fixed), out) && OGShadowsocksSealPiece(codec, variable, variableLength, out);
    free(variable);
    return ok;
}

static int OGVMessSealPlainChunk(OGProxyCodec *codec, const uint8_t *bytes, size_t length, OGProxyBuffer *out)
{
    uint16_t mask = OGShakeNext(&codec->sendShake);
    uint8_t size[2];
    size[0] = (uint8_t)(((uint16_t)length ^ mask) >> 8);
    size[1] = (uint8_t)((uint16_t)length ^ mask);
    return OGProxyBufferAppend(out, size, 2) && OGProxyBufferAppend(out, bytes, length);
}

static int OGVMessSealChunk(OGProxyCodec *codec, const uint8_t *bytes, size_t length, OGProxyBuffer *out)
{
    uint8_t nonce[12];
    if (codec->options.vmessSecurity == OGVMessSecurityZero) return OGProxyBufferAppend(out, bytes, length);
    if (codec->options.vmessSecurity == OGVMessSecurityNone) return OGVMessSealPlainChunk(codec, bytes, length, out);
    uint16_t padding = (uint16_t)(OGShakeNext(&codec->sendShake) % 64);
    uint16_t size = (uint16_t)(length + OGProxyTagSize + padding);
    uint16_t mask = OGShakeNext(&codec->sendShake);
    uint8_t *chunk = malloc(2 + length + OGProxyTagSize + padding);
    int ok;
    if (!chunk) return 0;
    chunk[0] = (uint8_t)((size ^ mask) >> 8);
    chunk[1] = (uint8_t)(size ^ mask);
    memcpy(nonce, codec->requestIV, 12);
    nonce[0] = (uint8_t)(codec->sendCounter >> 8);
    nonce[1] = (uint8_t)codec->sendCounter;
    codec->sendCounter++;
    ok = OGProxyAEADSeal(&codec->sendAEAD, nonce, NULL, 0, bytes, length, chunk + 2);
    if (padding) OGProxyRandom(chunk + 2 + length + OGProxyTagSize, padding);
    ok = ok && OGProxyBufferAppend(out, chunk, 2 + length + OGProxyTagSize + padding);
    free(chunk);
    return ok;
}

static void OGVMessBodyAEAD(OGProxyCodec *codec, const uint8_t key[16], OGProxyAEAD *aead)
{
    memset(aead, 0, sizeof(*aead));
    aead->nonceSize = 12;
    if (codec->options.vmessSecurity == OGVMessSecurityChaCha20Poly1305) {
        aead->kind = OGProxyAEADChaCha;
        aead->keyLength = 32;
        MD5(key, 16, aead->key);
        MD5(aead->key, 16, aead->key + 16);
    } else {
        aead->kind = OGProxyAEADAESGCM;
        aead->keyLength = 16;
        memcpy(aead->key, key, 16);
    }
}

static int OGVMessWriteHeader(OGProxyCodec *codec, OGProxyBuffer *out)
{
    static const char salt[] = "c48619fe-8f02-49e0-b9e9-edf763e17e21";
    uint8_t cmdKey[16], header[400], authID[16], nonce[8], kdf[32], authKey[32];
    uint8_t lengthBytes[2], sealedLength[18];
    uint8_t keyInput[16 + sizeof(salt)];
    uint8_t *sealedHeader;
    size_t length = 0, address;
    uint8_t padding = (uint8_t)(arc4random() % 16);
    uint64_t now = (uint64_t)time(NULL);
    uint32_t checksum;
    AES_KEY aesKey;
    int ok;

    memcpy(keyInput, codec->options.uuid, 16);
    memcpy(keyInput + 16, salt, sizeof(salt) - 1);
    MD5(keyInput, 16 + sizeof(salt) - 1, cmdKey);

    header[length++] = 1;
    memcpy(header + length, codec->requestIV, 16);
    length += 16;
    memcpy(header + length, codec->requestKey, 16);
    length += 16;
    header[length++] = codec->responseHeader;
    header[length++] = codec->options.vmessSecurity == OGVMessSecurityZero ? 0x00 : codec->options.vmessSecurity == OGVMessSecurityNone ? 0x01 | 0x04 : 0x01 | 0x04 | 0x08;
    header[length++] = (uint8_t)((padding << 4) | (codec->options.vmessSecurity == OGVMessSecurityZero ? OGVMessSecurityNone : codec->options.vmessSecurity));
    header[length++] = 0;
    header[length++] = codec->datagram ? 2 : 1;
    address = OGProxyWriteAddress(header + length, sizeof(header) - length - 20, codec->host, codec->port, 1, 1, 2, 3);
    if (!address) return 0;
    length += address;
    OGProxyRandom(header + length, padding);
    length += padding;
    checksum = OGFNV1a(header, length);
    header[length++] = (uint8_t)(checksum >> 24);
    header[length++] = (uint8_t)(checksum >> 16);
    header[length++] = (uint8_t)(checksum >> 8);
    header[length++] = (uint8_t)checksum;

    {
        uint8_t plain[16];
        uint32_t crc;
        for (int i = 0; i < 8; i++) plain[i] = (uint8_t)(now >> (56 - 8 * i));
        OGProxyRandom(plain + 8, 4);
        crc = OGCRC32(plain, 12);
        plain[12] = (uint8_t)(crc >> 24);
        plain[13] = (uint8_t)(crc >> 16);
        plain[14] = (uint8_t)(crc >> 8);
        plain[15] = (uint8_t)crc;
        OGVMessKDF(cmdKey, 16, authKey, "AES Auth ID Encryption", NULL, 0, NULL, 0);
        AES_set_encrypt_key(authKey, 128, &aesKey);
        AES_encrypt(plain, authID, &aesKey);
    }
    OGProxyRandom(nonce, sizeof(nonce));
    lengthBytes[0] = (uint8_t)(length >> 8);
    lengthBytes[1] = (uint8_t)length;
    {
        uint8_t key[32], iv[32];
        OGVMessKDF(cmdKey, 16, key, "VMess Header AEAD Key_Length", authID, 16, nonce, 8);
        OGVMessKDF(cmdKey, 16, iv, "VMess Header AEAD Nonce_Length", authID, 16, nonce, 8);
        if (!OGProxyAESGCM(1, key, 16, iv, authID, 16, lengthBytes, 2, sealedLength)) return 0;
    }
    sealedHeader = malloc(length + OGProxyTagSize);
    if (!sealedHeader) return 0;
    {
        uint8_t key[32];
        OGVMessKDF(cmdKey, 16, key, "VMess Header AEAD Key", authID, 16, nonce, 8);
        OGVMessKDF(cmdKey, 16, kdf, "VMess Header AEAD Nonce", authID, 16, nonce, 8);
        ok = OGProxyAESGCM(1, key, 16, kdf, authID, 16, header, length, sealedHeader);
    }
    ok = ok && OGProxyBufferAppend(out, authID, 16) && OGProxyBufferAppend(out, sealedLength, sizeof(sealedLength)) &&
        OGProxyBufferAppend(out, nonce, sizeof(nonce)) && OGProxyBufferAppend(out, sealedHeader, length + OGProxyTagSize);
    free(sealedHeader);
    return ok;
}

OGProxyCodec *OGProxyCodecCreate(const OGProxyCodecOptions *options, int datagram, const char *host, uint16_t port)
{
    OGProxyCodec *codec;
    size_t hostLength = strlen(host);
    if (!hostLength || hostLength >= sizeof(codec->host)) return NULL;
    if (options->protocol == OGProxyProtocolShadowsocks && datagram) return NULL;
    codec = calloc(1, sizeof(*codec));
    if (!codec) return NULL;
    codec->options = *options;
    codec->datagram = datagram;
    memcpy(codec->host, host, hostLength + 1);
    codec->port = port;
    if (options->protocol == OGProxyProtocolShadowsocks) {
        if (!OGShadowsocksLoadKeys(options, &codec->ssKeys)) {
            free(codec);
            return NULL;
        }
    } else if (options->protocol == OGProxyProtocolVMess) {
        uint8_t digest[32];
        OGProxyRandom(codec->requestKey, 16);
        OGProxyRandom(codec->requestIV, 16);
        OGProxyRandom(&codec->responseHeader, 1);
        SHA256(codec->requestKey, 16, digest);
        memcpy(codec->responseKey, digest, 16);
        SHA256(codec->requestIV, 16, digest);
        memcpy(codec->responseIV, digest, 16);
        OGVMessBodyAEAD(codec, codec->requestKey, &codec->sendAEAD);
        OGVMessBodyAEAD(codec, codec->responseKey, &codec->receiveAEAD);
        OGShakeInit(&codec->sendShake, codec->requestIV, 16);
        OGShakeInit(&codec->receiveShake, codec->responseIV, 16);
    }
    return codec;
}

static int OGTrojanWriteHeader(OGProxyCodec *codec, OGProxyBuffer *out)
{
    uint8_t digest[SHA224_DIGEST_LENGTH];
    char hex[SHA224_DIGEST_LENGTH * 2 + 1];
    uint8_t request[300];
    size_t length = 0, address;
    SHA224((const unsigned char *)codec->options.password, strlen(codec->options.password), digest);
    for (int i = 0; i < SHA224_DIGEST_LENGTH; i++) snprintf(hex + i * 2, 3, "%02x", digest[i]);
    request[length++] = '\r';
    request[length++] = '\n';
    request[length++] = codec->datagram ? 3 : 1;
    address = OGProxyWriteAddress(request + length, sizeof(request) - length, codec->host, codec->port, 0, 1, 3, 4);
    if (!address) return 0;
    length += address;
    request[length++] = '\r';
    request[length++] = '\n';
    return OGProxyBufferAppend(out, (const uint8_t *)hex, SHA224_DIGEST_LENGTH * 2) && OGProxyBufferAppend(out, request, length);
}

static int OGProxyEncodePacket(OGProxyCodec *codec, const uint8_t *payload, size_t length, OGProxyBuffer *out)
{
    if (codec->options.protocol == OGProxyProtocolVMess) return OGVMessSealChunk(codec, payload, length, out);
    {
        uint8_t frame[300];
        size_t address = OGProxyWriteAddress(frame, sizeof(frame), codec->host, codec->port, 0, 1, 3, 4);
        if (!address) return 0;
        frame[address++] = (uint8_t)(length >> 8);
        frame[address++] = (uint8_t)length;
        frame[address++] = '\r';
        frame[address++] = '\n';
        return OGProxyBufferAppend(out, frame, address) && OGProxyBufferAppend(out, payload, length);
    }
}

int OGProxyCodecEncode(OGProxyCodec *codec, const uint8_t *bytes, size_t length, OGProxyBuffer *out)
{
    if (!codec->headerSent) {
        if (codec->options.protocol == OGProxyProtocolTrojan) {
            if (!OGTrojanWriteHeader(codec, out)) return 0;
        } else if (codec->options.protocol == OGProxyProtocolVMess) {
            if (!OGVMessWriteHeader(codec, out)) return 0;
        } else if (!OGShadowsocksWriteHeader(codec, &bytes, &length, out)) {
            return 0;
        }
        codec->headerSent = 1;
    }
    if (codec->datagram) {
        if (!OGProxyBufferAppend(&codec->pending, bytes, length)) return 0;
        while (codec->pending.length >= 2) {
            size_t packet = ((size_t)codec->pending.data[0] << 8) | codec->pending.data[1];
            if (codec->pending.length < 2 + packet) break;
            if (!OGProxyEncodePacket(codec, codec->pending.data + 2, packet, out)) return 0;
            OGProxyBufferConsume(&codec->pending, 2 + packet);
        }
        return 1;
    }
    if (codec->options.protocol == OGProxyProtocolTrojan) return OGProxyBufferAppend(out, bytes, length);
    while (length) {
        size_t limit = codec->options.protocol == OGProxyProtocolShadowsocks ? OGShadowsocksChunkLimit : OGVMessChunkLimit;
        size_t chunk = length < limit ? length : limit;
        int ok = codec->options.protocol == OGProxyProtocolShadowsocks ? OGShadowsocksSealChunk(codec, bytes, chunk, out)
                                                                       : OGVMessSealChunk(codec, bytes, chunk, out);
        if (!ok) return 0;
        bytes += chunk;
        length -= chunk;
    }
    return 1;
}

static int OGProxyEmitPacket(OGProxyBuffer *out, const uint8_t *payload, size_t length)
{
    uint8_t prefix[2] = {(uint8_t)(length >> 8), (uint8_t)length};
    return OGProxyBufferAppend(out, prefix, 2) && OGProxyBufferAppend(out, payload, length);
}

static int OGShadowsocksDecode(OGProxyCodec *codec, OGProxyBuffer *out)
{
    OGProxyBuffer *input = &codec->input;
    OGShadowsocksKeys *keys = &codec->ssKeys;
    if (codec->ssStage == 0) {
        if (input->length < keys->keyLength) return 1;
        OGShadowsocksAEAD(codec->options.method, keys, input->data, keys->keyLength, &codec->receiveAEAD);
        OGProxyBufferConsume(input, keys->keyLength);
        codec->ssStage = keys->is2022 ? 1 : 3;
    }
    if (codec->ssStage == 1) {
        size_t fixedLength = 1 + 8 + keys->keyLength + 2;
        uint8_t fixed[1 + 8 + 32 + 2];
        if (input->length < fixedLength + OGProxyTagSize) return 1;
        if (!OGShadowsocksOpenPiece(codec, input->data, fixedLength + OGProxyTagSize, fixed)) return 0;
        OGProxyBufferConsume(input, fixedLength + OGProxyTagSize);
        if (fixed[0] != 1 || !OGShadowsocksTimestampValid(OGReadBigEndian64(fixed + 1)) ||
            memcmp(fixed + 9, codec->requestSalt, keys->keyLength) != 0) return 0;
        codec->firstPayloadLength = ((size_t)fixed[9 + keys->keyLength] << 8) | fixed[10 + keys->keyLength];
        codec->ssStage = 2;
    }
    if (codec->ssStage == 2) {
        size_t length = codec->firstPayloadLength;
        uint8_t *plain;
        if (input->length < length + OGProxyTagSize) return 1;
        plain = malloc(length ? length : 1);
        if (!plain || !OGShadowsocksOpenPiece(codec, input->data, length + OGProxyTagSize, plain) || !OGProxyBufferAppend(out, plain, length)) {
            free(plain);
            return 0;
        }
        free(plain);
        OGProxyBufferConsume(input, length + OGProxyTagSize);
        codec->ssStage = 3;
    }
    for (;;) {
        uint8_t lengthBytes[2];
        size_t length;
        uint8_t *plain;
        if (!codec->hasChunkSize) {
            if (input->length < 2 + OGProxyTagSize) return 1;
            if (!OGShadowsocksOpenPiece(codec, input->data, 2 + OGProxyTagSize, lengthBytes)) return 0;
            codec->chunkSize = ((size_t)lengthBytes[0] << 8) | lengthBytes[1];
            if (codec->chunkSize > (keys->is2022 ? OGShadowsocks2022ChunkLimit : OGShadowsocksChunkLimit)) return 0;
            codec->hasChunkSize = 1;
            OGProxyBufferConsume(input, 2 + OGProxyTagSize);
        }
        length = codec->chunkSize;
        if (input->length < length + OGProxyTagSize) return 1;
        plain = malloc(length ? length : 1);
        if (!plain || !OGShadowsocksOpenPiece(codec, input->data, length + OGProxyTagSize, plain) || !OGProxyBufferAppend(out, plain, length)) {
            free(plain);
            return 0;
        }
        free(plain);
        OGProxyBufferConsume(input, length + OGProxyTagSize);
        codec->hasChunkSize = 0;
    }
}

static int OGVMessDecodeHeader(OGProxyCodec *codec)
{
    OGProxyBuffer *input = &codec->input;
    uint8_t key[32], iv[32], lengthBytes[2], *plain;
    size_t length;
    if (input->length < 18) return 1;
    OGVMessKDF(codec->responseKey, 16, key, "AEAD Resp Header Len Key", NULL, 0, NULL, 0);
    OGVMessKDF(codec->responseIV, 16, iv, "AEAD Resp Header Len IV", NULL, 0, NULL, 0);
    if (!OGProxyAESGCM(0, key, 16, iv, NULL, 0, input->data, 18, lengthBytes)) return 0;
    length = ((size_t)lengthBytes[0] << 8) | lengthBytes[1];
    if (length < 4) return 0;
    if (input->length < 18 + length + OGProxyTagSize) return 1;
    plain = malloc(length);
    if (!plain) return 0;
    OGVMessKDF(codec->responseKey, 16, key, "AEAD Resp Header Key", NULL, 0, NULL, 0);
    OGVMessKDF(codec->responseIV, 16, iv, "AEAD Resp Header IV", NULL, 0, NULL, 0);
    if (!OGProxyAESGCM(0, key, 16, iv, NULL, 0, input->data + 18, length + OGProxyTagSize, plain) || plain[0] != codec->responseHeader) {
        free(plain);
        return 0;
    }
    free(plain);
    OGProxyBufferConsume(input, 18 + length + OGProxyTagSize);
    codec->headerReceived = 1;
    return 1;
}

static int OGVMessDecode(OGProxyCodec *codec, OGProxyBuffer *out)
{
    OGProxyBuffer *input = &codec->input;
    if (!codec->headerReceived) {
        if (!OGVMessDecodeHeader(codec)) return 0;
        if (!codec->headerReceived) return 1;
    }
    if (codec->options.vmessSecurity == OGVMessSecurityZero) {
        int ok = codec->datagram ? 0 : OGProxyBufferAppend(out, input->data, input->length);
        OGProxyBufferConsume(input, input->length);
        return ok;
    }
    while (!codec->ended && codec->options.vmessSecurity == OGVMessSecurityNone) {
        if (!codec->hasChunkSize) {
            uint16_t mask;
            if (input->length < 2) return 1;
            mask = OGShakeNext(&codec->receiveShake);
            codec->chunkSize = (uint16_t)(((input->data[0] << 8) | input->data[1]) ^ mask);
            codec->hasChunkSize = 1;
            OGProxyBufferConsume(input, 2);
            if (!codec->chunkSize) {
                codec->ended = 1;
                break;
            }
        }
        if (input->length < codec->chunkSize) return 1;
        if (!(codec->datagram ? OGProxyEmitPacket(out, input->data, codec->chunkSize) : OGProxyBufferAppend(out, input->data, codec->chunkSize))) return 0;
        OGProxyBufferConsume(input, codec->chunkSize);
        codec->hasChunkSize = 0;
    }
    while (!codec->ended) {
        uint8_t nonce[12];
        uint8_t *plain;
        size_t body;
        if (!codec->hasChunkSize) {
            uint16_t padding, mask, size;
            if (input->length < 2) return 1;
            padding = (uint16_t)(OGShakeNext(&codec->receiveShake) % 64);
            mask = OGShakeNext(&codec->receiveShake);
            size = (uint16_t)(((input->data[0] << 8) | input->data[1]) ^ mask);
            if (size < OGProxyTagSize + padding) return 0;
            codec->chunkSize = size;
            codec->chunkPadding = padding;
            codec->hasChunkSize = 1;
            OGProxyBufferConsume(input, 2);
        }
        if (input->length < codec->chunkSize) return 1;
        body = codec->chunkSize - codec->chunkPadding;
        if (body == OGProxyTagSize) {
            codec->ended = 1;
            OGProxyBufferConsume(input, codec->chunkSize);
            codec->hasChunkSize = 0;
            break;
        }
        memcpy(nonce, codec->responseIV, 12);
        nonce[0] = (uint8_t)(codec->receiveCounter >> 8);
        nonce[1] = (uint8_t)codec->receiveCounter;
        codec->receiveCounter++;
        plain = malloc(body);
        if (!plain || !OGProxyAEADOpen(&codec->receiveAEAD, nonce, NULL, 0, input->data, body, plain)) {
            free(plain);
            return 0;
        }
        if (!(codec->datagram ? OGProxyEmitPacket(out, plain, body - OGProxyTagSize) : OGProxyBufferAppend(out, plain, body - OGProxyTagSize))) {
            free(plain);
            return 0;
        }
        free(plain);
        OGProxyBufferConsume(input, codec->chunkSize);
        codec->hasChunkSize = 0;
    }
    return 1;
}

static int OGTrojanDecodeDatagrams(OGProxyCodec *codec, OGProxyBuffer *out)
{
    OGProxyBuffer *input = &codec->input;
    for (;;) {
        size_t address = OGProxyReadSOCKSAddress(input->data, input->length, NULL, 0, NULL);
        size_t length;
        if (address == (size_t)-1) return 0;
        if (!address || input->length < address + 4) return 1;
        length = ((size_t)input->data[address] << 8) | input->data[address + 1];
        if (input->data[address + 2] != '\r' || input->data[address + 3] != '\n') return 0;
        if (input->length < address + 4 + length) return 1;
        if (!OGProxyEmitPacket(out, input->data + address + 4, length)) return 0;
        OGProxyBufferConsume(input, address + 4 + length);
    }
}

int OGProxyCodecDecode(OGProxyCodec *codec, const uint8_t *bytes, size_t length, OGProxyBuffer *out)
{
    if (codec->options.protocol == OGProxyProtocolTrojan && !codec->datagram) return OGProxyBufferAppend(out, bytes, length);
    if (!OGProxyBufferAppend(&codec->input, bytes, length)) return 0;
    if (codec->options.protocol == OGProxyProtocolTrojan) return OGTrojanDecodeDatagrams(codec, out);
    if (codec->options.protocol == OGProxyProtocolShadowsocks) return OGShadowsocksDecode(codec, out);
    return OGVMessDecode(codec, out);
}

int OGProxyCodecEnded(const OGProxyCodec *codec)
{
    return codec->ended;
}

void OGProxyCodecDestroy(OGProxyCodec *codec)
{
    if (!codec) return;
    OGProxyBufferFree(&codec->input);
    OGProxyBufferFree(&codec->pending);
    crypto_wipe(codec, sizeof(*codec));
    free(codec);
}

OGShadowsocksPacketSession *OGShadowsocksPacketSessionCreate(const OGProxyCodecOptions *options)
{
    OGShadowsocksPacketSession *session = calloc(1, sizeof(*session));
    if (!session) return NULL;
    session->options = *options;
    if (options->protocol != OGProxyProtocolShadowsocks || !OGShadowsocksLoadKeys(options, &session->keys)) {
        free(session);
        return NULL;
    }
    OGProxyRandom(session->sessionID, sizeof(session->sessionID));
    if (session->keys.is2022) {
        if (options->method == OGShadowsocks2022ChaCha20Poly1305) {
            session->sendAEAD.kind = OGProxyAEADXChaCha;
            session->sendAEAD.keyLength = 32;
            session->sendAEAD.nonceSize = 24;
            memcpy(session->sendAEAD.key, session->keys.keys[0], 32);
            session->receiveAEAD = session->sendAEAD;
        } else {
            OGShadowsocksAEAD(options->method, &session->keys, session->sessionID, sizeof(session->sessionID), &session->sendAEAD);
        }
    }
    return session;
}

void OGShadowsocksPacketSessionDestroy(OGShadowsocksPacketSession *session)
{
    if (!session) return;
    crypto_wipe(session, sizeof(*session));
    free(session);
}

static int OGShadowsocksSealLegacyPacket(OGShadowsocksPacketSession *session, const uint8_t *plain, size_t length, OGProxyBuffer *out)
{
    uint8_t salt[32], nonce[24];
    OGProxyAEAD aead;
    uint8_t *sealed = malloc(length + OGProxyTagSize);
    int ok;
    OGProxyRandom(salt, session->keys.keyLength);
    OGShadowsocksAEAD(session->options.method, &session->keys, salt, session->keys.keyLength, &aead);
    memset(nonce, 0, sizeof(nonce));
    ok = sealed && OGProxyAEADSeal(&aead, nonce, NULL, 0, plain, length, sealed) &&
        OGProxyBufferAppend(out, salt, session->keys.keyLength) && OGProxyBufferAppend(out, sealed, length + OGProxyTagSize);
    free(sealed);
    return ok;
}

int OGShadowsocksPacketSeal(OGShadowsocksPacketSession *session, const char *host, uint16_t port, const uint8_t *payload, size_t length, OGProxyBuffer *out)
{
    OGShadowsocksKeys *keys = &session->keys;
    uint8_t header[16], *plain, *sealed;
    size_t padding = 0, offset = 0, address;
    int ok;
    plain = malloc(16 + 1 + 8 + 2 + OGShadowsocksPaddingLimit + 300 + length);
    if (!plain) return 0;
    if (!keys->is2022) {
        address = OGProxyWriteAddress(plain, 300, host, port, 0, 1, 3, 4);
        if (length) memcpy(plain + address, payload, length);
        ok = address && OGShadowsocksSealLegacyPacket(session, plain, address + length, out);
        free(plain);
        return ok;
    }
    memcpy(header, session->sessionID, 8);
    OGWriteBigEndian64(header + 8, session->packetID++);
    if (port == 53 && length < OGShadowsocksPaddingLimit) padding = 1 + arc4random() % (OGShadowsocksPaddingLimit - length);
    if (session->options.method == OGShadowsocks2022ChaCha20Poly1305) {
        memcpy(plain, header, 16);
        offset = 16;
    }
    plain[offset++] = 0;
    OGWriteBigEndian64(plain + offset, (uint64_t)time(NULL));
    offset += 8;
    plain[offset++] = (uint8_t)(padding >> 8);
    plain[offset++] = (uint8_t)padding;
    OGProxyRandom(plain + offset, padding);
    offset += padding;
    address = OGProxyWriteAddress(plain + offset, 300, host, port, 0, 1, 3, 4);
    if (!address) {
        free(plain);
        return 0;
    }
    offset += address;
    if (length) memcpy(plain + offset, payload, length);
    offset += length;
    sealed = malloc(offset + OGProxyTagSize);
    if (!sealed) {
        free(plain);
        return 0;
    }
    if (session->options.method == OGShadowsocks2022ChaCha20Poly1305) {
        uint8_t nonce[24];
        OGProxyRandom(nonce, sizeof(nonce));
        ok = OGProxyAEADSeal(&session->sendAEAD, nonce, NULL, 0, plain, offset, sealed) &&
            OGProxyBufferAppend(out, nonce, sizeof(nonce)) && OGProxyBufferAppend(out, sealed, offset + OGProxyTagSize);
    } else {
        uint8_t encrypted[16];
        OGAESBlock(1, keys->keys[0], keys->keyLength, header, encrypted);
        ok = OGProxyAEADSeal(&session->sendAEAD, header + 4, NULL, 0, plain, offset, sealed) && OGProxyBufferAppend(out, encrypted, 16);
        for (size_t i = 0; ok && i + 1 < keys->count; i++) {
            uint8_t identity[16];
            for (int j = 0; j < 16; j++) identity[j] = keys->keyHashes[i + 1][j] ^ header[j];
            OGAESBlock(1, keys->keys[i], keys->keyLength, identity, identity);
            ok = OGProxyBufferAppend(out, identity, 16);
        }
        ok = ok && OGProxyBufferAppend(out, sealed, offset + OGProxyTagSize);
    }
    free(sealed);
    free(plain);
    return ok;
}

static int OGShadowsocksOpen2022Body(OGShadowsocksPacketSession *session, const uint8_t *body, size_t length, OGProxyBuffer *payload)
{
    size_t padding, address;
    if (length < 1 + 8 + 8 + 2 || body[0] != 1 || !OGShadowsocksTimestampValid(OGReadBigEndian64(body + 1)) ||
        memcmp(body + 9, session->sessionID, 8) != 0) return 0;
    padding = ((size_t)body[17] << 8) | body[18];
    if (19 + padding > length) return 0;
    address = OGProxyReadSOCKSAddress(body + 19 + padding, length - 19 - padding, NULL, 0, NULL);
    if (!address || address == (size_t)-1) return 0;
    return OGProxyBufferAppend(payload, body + 19 + padding + address, length - 19 - padding - address);
}

int OGShadowsocksPacketOpen(OGShadowsocksPacketSession *session, const uint8_t *packet, size_t length, OGProxyBuffer *payload)
{
    OGShadowsocksKeys *keys = &session->keys;
    uint8_t *plain;
    int ok;
    if (!keys->is2022) {
        uint8_t nonce[24];
        OGProxyAEAD aead;
        size_t address;
        if (length < keys->keyLength + OGProxyTagSize) return 0;
        OGShadowsocksAEAD(session->options.method, keys, packet, keys->keyLength, &aead);
        memset(nonce, 0, sizeof(nonce));
        plain = malloc(length - keys->keyLength - OGProxyTagSize + 1);
        if (!plain) return 0;
        ok = OGProxyAEADOpen(&aead, nonce, NULL, 0, packet + keys->keyLength, length - keys->keyLength, plain);
        address = ok ? OGProxyReadSOCKSAddress(plain, length - keys->keyLength - OGProxyTagSize, NULL, 0, NULL) : 0;
        ok = ok && address && address != (size_t)-1 &&
            OGProxyBufferAppend(payload, plain + address, length - keys->keyLength - OGProxyTagSize - address);
        free(plain);
        return ok;
    }
    if (session->options.method == OGShadowsocks2022ChaCha20Poly1305) {
        if (length < 24 + 16 + OGProxyTagSize) return 0;
        plain = malloc(length - 24 - OGProxyTagSize);
        if (!plain) return 0;
        ok = OGProxyAEADOpen(&session->receiveAEAD, packet, NULL, 0, packet + 24, length - 24, plain) &&
            OGShadowsocksOpen2022Body(session, plain + 16, length - 24 - OGProxyTagSize - 16, payload);
        free(plain);
        return ok;
    }
    {
        uint8_t header[16];
        OGProxyAEAD aead;
        int known;
        if (length < 16 + OGProxyTagSize) return 0;
        OGAESBlock(0, keys->keys[keys->count - 1], keys->keyLength, packet, header);
        known = session->hasServerSession && memcmp(session->serverSessionID, header, 8) == 0;
        if (known) aead = session->receiveAEAD;
        else OGShadowsocksAEAD(session->options.method, keys, header, 8, &aead);
        plain = malloc(length - 16 - OGProxyTagSize + 1);
        if (!plain) return 0;
        ok = OGProxyAEADOpen(&aead, header + 4, NULL, 0, packet + 16, length - 16, plain) &&
            OGShadowsocksOpen2022Body(session, plain, length - 16 - OGProxyTagSize, payload);
        free(plain);
        if (ok && !known) {
            memcpy(session->serverSessionID, header, 8);
            session->hasServerSession = 1;
            session->receiveAEAD = aead;
        }
        return ok;
    }
}

static int OGProxyStreamWrite(const OGCoreStream *stream, const uint8_t *bytes, size_t length)
{
    return stream->write(stream->context, bytes, length);
}

static int OGProxyStreamRead(const OGCoreStream *stream, uint8_t *bytes, size_t length)
{
    size_t offset = 0;
    while (offset < length) {
        ssize_t received = stream->read(stream->context, bytes + offset, length - offset);
        if (received == OGCoreStreamAgain) {
            if (!stream->pending || !stream->pending(stream->context)) {
                struct pollfd descriptor;
                descriptor.fd = stream->descriptor(stream->context);
                descriptor.events = POLLIN;
                descriptor.revents = 0;
                if (poll(&descriptor, 1, 20000) <= 0) return 0;
            }
            continue;
        }
        if (received <= 0) return 0;
        offset += (size_t)received;
    }
    return 1;
}

int OGProxySOCKSConnect(const OGCoreStream *stream, const char *username, const char *password, int udp,
                        const char *host, uint16_t port, char *boundHost, size_t boundHostCapacity, uint16_t *boundPort)
{
    int authenticate = username && username[0];
    uint8_t greeting[4] = {5, (uint8_t)(authenticate ? 2 : 1), 0, 2};
    uint8_t reply[300], request[300];
    size_t length = 3, address;
    if (!OGProxyStreamWrite(stream, greeting, authenticate ? 4 : 3) || !OGProxyStreamRead(stream, reply, 2) || reply[0] != 5) return 0;
    if (reply[1] == 2) {
        size_t userLength = strlen(username ? username : ""), passwordLength = strlen(password ? password : "");
        uint8_t credentials[3 + 255 + 255];
        if (!authenticate || userLength > 255 || passwordLength > 255) return 0;
        credentials[0] = 1;
        credentials[1] = (uint8_t)userLength;
        memcpy(credentials + 2, username, userLength);
        credentials[2 + userLength] = (uint8_t)passwordLength;
        memcpy(credentials + 3 + userLength, password, passwordLength);
        if (!OGProxyStreamWrite(stream, credentials, 3 + userLength + passwordLength) || !OGProxyStreamRead(stream, reply, 2) || reply[1] != 0) return 0;
    } else if (reply[1] != 0) {
        return 0;
    }
    request[0] = 5;
    request[1] = udp ? 3 : 1;
    request[2] = 0;
    address = OGProxyWriteAddress(request + length, sizeof(request) - length, udp ? "0.0.0.0" : host, udp ? 0 : port, 0, 1, 3, 4);
    if (!address || !OGProxyStreamWrite(stream, request, length + address) || !OGProxyStreamRead(stream, reply, 5) || reply[0] != 5 || reply[1] != 0) return 0;
    {
        size_t remaining = reply[3] == 1 ? 5 : reply[3] == 4 ? 17 : reply[3] == 3 ? (size_t)reply[4] + 2 : 0;
        if (!remaining || !OGProxyStreamRead(stream, reply + 5, remaining)) return 0;
        memmove(reply, reply + 3, 2 + remaining);
        if (OGProxyReadSOCKSAddress(reply, 2 + remaining, boundHost, boundHostCapacity, boundPort) == 0) return 0;
    }
    return 1;
}

int OGProxyHTTPConnect(const OGCoreStream *stream, const char *username, const char *password, const char *host, uint16_t port)
{
    char request[2048], response[8192];
    size_t length = 0, received = 0;
    int ipv6 = strchr(host, ':') != NULL;
    length += (size_t)snprintf(request + length, sizeof(request) - length, ipv6 ? "CONNECT [%s]:%u HTTP/1.1\r\nHost: [%s]:%u\r\n" : "CONNECT %s:%u HTTP/1.1\r\nHost: %s:%u\r\n",
                               host, (unsigned)port, host, (unsigned)port);
    if (username && username[0]) {
        char credentials[600];
        char encoded[820];
        int credentialsLength = snprintf(credentials, sizeof(credentials), "%s:%s", username, password ? password : "");
        if (credentialsLength < 0 || (size_t)credentialsLength >= sizeof(credentials)) return 0;
        EVP_EncodeBlock((unsigned char *)encoded, (const unsigned char *)credentials, credentialsLength);
        length += (size_t)snprintf(request + length, sizeof(request) - length, "Proxy-Authorization: Basic %s\r\n", encoded);
    }
    length += (size_t)snprintf(request + length, sizeof(request) - length, "Proxy-Connection: Keep-Alive\r\n\r\n");
    if (length >= sizeof(request) || !OGProxyStreamWrite(stream, (const uint8_t *)request, length)) return 0;
    while (received < sizeof(response) - 1) {
        if (!OGProxyStreamRead(stream, (uint8_t *)response + received, 1)) return 0;
        received++;
        if (received >= 4 && memcmp(response + received - 4, "\r\n\r\n", 4) == 0) break;
    }
    response[received] = 0;
    return received > 12 && strncmp(response, "HTTP/1.", 7) == 0 && response[9] == '2';
}
