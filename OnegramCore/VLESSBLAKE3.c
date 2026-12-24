#include "VLESSBLAKE3.h"
#include <string.h>

enum {
    VLBLAKE3ChunkStart = 1,
    VLBLAKE3ChunkEnd = 2,
    VLBLAKE3Parent = 4,
    VLBLAKE3Root = 8,
    VLBLAKE3DeriveContext = 32,
    VLBLAKE3DeriveMaterial = 64,
    VLBLAKE3BlockLength = 64,
    VLBLAKE3ChunkLength = 1024,
    VLBLAKE3StackDepth = 54
};

static const uint32_t VLBLAKE3Initial[8] = {
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
};

static const uint8_t VLBLAKE3Schedule[7][16] = {
    {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15},
    {2, 6, 3, 10, 7, 0, 4, 13, 1, 11, 12, 5, 9, 14, 15, 8},
    {3, 4, 10, 12, 13, 2, 7, 14, 6, 5, 9, 0, 11, 15, 8, 1},
    {10, 7, 12, 9, 14, 3, 13, 15, 4, 0, 11, 2, 5, 8, 1, 6},
    {12, 13, 9, 11, 15, 10, 14, 8, 7, 2, 5, 3, 0, 1, 6, 4},
    {9, 14, 11, 5, 8, 12, 15, 1, 13, 3, 0, 10, 2, 6, 4, 7},
    {11, 15, 5, 0, 1, 9, 8, 6, 14, 10, 2, 12, 3, 4, 7, 13}
};

typedef struct {
    uint32_t key[8];
    uint32_t chaining[8];
    uint8_t block[VLBLAKE3BlockLength];
    size_t blockLength;
    size_t blocksCompressed;
    uint64_t chunkCounter;
    uint32_t flags;
    uint32_t stack[VLBLAKE3StackDepth][8];
    size_t stackLength;
} VLBLAKE3;

static uint32_t VLBLAKE3Rotate(uint32_t value, unsigned shift)
{
    return (value >> shift) | (value << (32 - shift));
}

static uint32_t VLBLAKE3Load(const uint8_t *bytes)
{
    return (uint32_t)bytes[0] | ((uint32_t)bytes[1] << 8) | ((uint32_t)bytes[2] << 16) | ((uint32_t)bytes[3] << 24);
}

static void VLBLAKE3Store(uint8_t *bytes, uint32_t value)
{
    bytes[0] = (uint8_t)value;
    bytes[1] = (uint8_t)(value >> 8);
    bytes[2] = (uint8_t)(value >> 16);
    bytes[3] = (uint8_t)(value >> 24);
}

#define VL_BLAKE3_MIX(a, b, c, d, x, y) \
    state[a] += state[b] + (x); state[d] = VLBLAKE3Rotate(state[d] ^ state[a], 16); \
    state[c] += state[d]; state[b] = VLBLAKE3Rotate(state[b] ^ state[c], 12); \
    state[a] += state[b] + (y); state[d] = VLBLAKE3Rotate(state[d] ^ state[a], 8); \
    state[c] += state[d]; state[b] = VLBLAKE3Rotate(state[b] ^ state[c], 7)

static void VLBLAKE3Compress(const uint32_t chaining[8], const uint32_t words[16], uint64_t counter,
                             uint32_t blockLength, uint32_t flags, uint32_t out[8])
{
    uint32_t state[16];
    memcpy(state, chaining, 8 * sizeof(uint32_t));
    memcpy(state + 8, VLBLAKE3Initial, 4 * sizeof(uint32_t));
    state[12] = (uint32_t)counter;
    state[13] = (uint32_t)(counter >> 32);
    state[14] = blockLength;
    state[15] = flags;
    for (int round = 0; round < 7; round++) {
        const uint8_t *s = VLBLAKE3Schedule[round];
        VL_BLAKE3_MIX(0, 4, 8, 12, words[s[0]], words[s[1]]);
        VL_BLAKE3_MIX(1, 5, 9, 13, words[s[2]], words[s[3]]);
        VL_BLAKE3_MIX(2, 6, 10, 14, words[s[4]], words[s[5]]);
        VL_BLAKE3_MIX(3, 7, 11, 15, words[s[6]], words[s[7]]);
        VL_BLAKE3_MIX(0, 5, 10, 15, words[s[8]], words[s[9]]);
        VL_BLAKE3_MIX(1, 6, 11, 12, words[s[10]], words[s[11]]);
        VL_BLAKE3_MIX(2, 7, 8, 13, words[s[12]], words[s[13]]);
        VL_BLAKE3_MIX(3, 4, 9, 14, words[s[14]], words[s[15]]);
    }
    for (int i = 0; i < 8; i++) out[i] = state[i] ^ state[i + 8];
}

static void VLBLAKE3BlockWords(const uint8_t block[VLBLAKE3BlockLength], uint32_t words[16])
{
    for (int i = 0; i < 16; i++) words[i] = VLBLAKE3Load(block + 4 * i);
}

static void VLBLAKE3Begin(VLBLAKE3 *hasher, const uint32_t key[8], uint32_t flags)
{
    memset(hasher, 0, sizeof(*hasher));
    memcpy(hasher->key, key, sizeof(hasher->key));
    memcpy(hasher->chaining, key, sizeof(hasher->chaining));
    hasher->flags = flags;
}

static uint32_t VLBLAKE3StartFlag(const VLBLAKE3 *hasher)
{
    return hasher->blocksCompressed ? 0 : VLBLAKE3ChunkStart;
}

static void VLBLAKE3Merge(const VLBLAKE3 *hasher, const uint32_t left[8], const uint32_t right[8], uint32_t extra, uint32_t out[8])
{
    uint32_t words[16];
    memcpy(words, left, 8 * sizeof(uint32_t));
    memcpy(words + 8, right, 8 * sizeof(uint32_t));
    VLBLAKE3Compress(hasher->key, words, 0, VLBLAKE3BlockLength, hasher->flags | VLBLAKE3Parent | extra, out);
}

static void VLBLAKE3FinishChunk(VLBLAKE3 *hasher)
{
    uint32_t words[16], value[8];
    uint64_t total = hasher->chunkCounter + 1;
    memset(hasher->block + hasher->blockLength, 0, VLBLAKE3BlockLength - hasher->blockLength);
    VLBLAKE3BlockWords(hasher->block, words);
    VLBLAKE3Compress(hasher->chaining, words, hasher->chunkCounter, (uint32_t)hasher->blockLength,
                     hasher->flags | VLBLAKE3StartFlag(hasher) | VLBLAKE3ChunkEnd, value);
    while ((total & 1) == 0) {
        VLBLAKE3Merge(hasher, hasher->stack[--hasher->stackLength], value, 0, value);
        total >>= 1;
    }
    memcpy(hasher->stack[hasher->stackLength++], value, sizeof(value));
    memcpy(hasher->chaining, hasher->key, sizeof(hasher->chaining));
    hasher->chunkCounter++;
    hasher->blockLength = 0;
    hasher->blocksCompressed = 0;
}

static void VLBLAKE3Absorb(VLBLAKE3 *hasher, const uint8_t *data, size_t length)
{
    while (length) {
        size_t room, take;
        if (hasher->blockLength == VLBLAKE3BlockLength) {
            if (hasher->blocksCompressed == VLBLAKE3ChunkLength / VLBLAKE3BlockLength - 1) {
                VLBLAKE3FinishChunk(hasher);
            } else {
                uint32_t words[16];
                VLBLAKE3BlockWords(hasher->block, words);
                VLBLAKE3Compress(hasher->chaining, words, hasher->chunkCounter, VLBLAKE3BlockLength,
                                 hasher->flags | VLBLAKE3StartFlag(hasher), hasher->chaining);
                hasher->blocksCompressed++;
                hasher->blockLength = 0;
            }
        }
        room = VLBLAKE3BlockLength - hasher->blockLength;
        take = length < room ? length : room;
        memcpy(hasher->block + hasher->blockLength, data, take);
        hasher->blockLength += take;
        data += take;
        length -= take;
    }
}

static void VLBLAKE3Finish(VLBLAKE3 *hasher, uint8_t out[VL_BLAKE3_LEN])
{
    uint32_t words[16], value[8];
    memset(hasher->block + hasher->blockLength, 0, VLBLAKE3BlockLength - hasher->blockLength);
    VLBLAKE3BlockWords(hasher->block, words);
    if (!hasher->stackLength) {
        VLBLAKE3Compress(hasher->chaining, words, hasher->chunkCounter, (uint32_t)hasher->blockLength,
                         hasher->flags | VLBLAKE3StartFlag(hasher) | VLBLAKE3ChunkEnd | VLBLAKE3Root, value);
    } else {
        VLBLAKE3Compress(hasher->chaining, words, hasher->chunkCounter, (uint32_t)hasher->blockLength,
                         hasher->flags | VLBLAKE3StartFlag(hasher) | VLBLAKE3ChunkEnd, value);
        while (hasher->stackLength > 1) VLBLAKE3Merge(hasher, hasher->stack[--hasher->stackLength], value, 0, value);
        VLBLAKE3Merge(hasher, hasher->stack[0], value, VLBLAKE3Root, value);
    }
    for (int i = 0; i < 8; i++) VLBLAKE3Store(out + 4 * i, value[i]);
    memset(hasher, 0, sizeof(*hasher));
}

void VLBLAKE3Hash(const uint8_t *data, size_t length, uint8_t out[VL_BLAKE3_LEN])
{
    VLBLAKE3 hasher;
    VLBLAKE3Begin(&hasher, VLBLAKE3Initial, 0);
    VLBLAKE3Absorb(&hasher, data, length);
    VLBLAKE3Finish(&hasher, out);
}

void VLBLAKE3DeriveKey(const uint8_t *context, size_t contextLength,
                       const uint8_t *material, size_t materialLength,
                       uint8_t out[VL_BLAKE3_LEN])
{
    VLBLAKE3 hasher;
    uint8_t contextKey[VL_BLAKE3_LEN];
    uint32_t key[8];
    VLBLAKE3Begin(&hasher, VLBLAKE3Initial, VLBLAKE3DeriveContext);
    VLBLAKE3Absorb(&hasher, context, contextLength);
    VLBLAKE3Finish(&hasher, contextKey);
    for (int i = 0; i < 8; i++) key[i] = VLBLAKE3Load(contextKey + 4 * i);
    VLBLAKE3Begin(&hasher, key, VLBLAKE3DeriveMaterial);
    VLBLAKE3Absorb(&hasher, material, materialLength);
    VLBLAKE3Finish(&hasher, out);
    memset(contextKey, 0, sizeof(contextKey));
    memset(key, 0, sizeof(key));
}
