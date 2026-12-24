#include "OGCoreBrotli.h"
#include "OGCoreBrotliData.h"
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <zlib.h>

enum {
    OGCoreBrotliMaximumBits = 15,
    OGCoreBrotliLiteralAlphabet = 256,
    OGCoreBrotliCommandAlphabet = 704,
    OGCoreBrotliCountAlphabet = 26,
    OGCoreBrotliDistanceAlphabetLimit = 16 + 120 + (48 << 3),
    OGCoreBrotliTypeLimit = 256,
    OGCoreBrotliWordMinimum = 4,
    OGCoreBrotliWordMaximum = 24
};

typedef struct {
    uint16_t counts[OGCoreBrotliMaximumBits + 1];
    uint16_t *symbols;
    uint16_t single;
    int trivial;
} OGCoreBrotliCode;

typedef struct {
    const uint8_t *input;
    size_t length;
    size_t position;
    uint64_t window;
    unsigned available;
    int failed;
} OGCoreBrotliBits;

typedef struct {
    uint32_t types;
    uint32_t current;
    uint32_t previous;
    uint32_t remaining;
    OGCoreBrotliCode typeCode;
    OGCoreBrotliCode countCode;
} OGCoreBrotliBlocks;

static const uint16_t OGCoreBrotliCountBase[OGCoreBrotliCountAlphabet] = {
    1, 5, 9, 13, 17, 25, 33, 41, 49, 65, 81, 97, 113, 145, 177, 209, 241, 305, 369, 497, 753, 1265, 2289, 4337, 8433, 16625
};
static const uint8_t OGCoreBrotliCountExtra[OGCoreBrotliCountAlphabet] = {
    2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 6, 6, 7, 8, 9, 10, 11, 12, 13, 24
};
static const uint16_t OGCoreBrotliInsertBase[24] = {
    0, 1, 2, 3, 4, 5, 6, 8, 10, 14, 18, 26, 34, 50, 66, 98, 130, 194, 322, 578, 1090, 2114, 6210, 22594
};
static const uint8_t OGCoreBrotliInsertExtra[24] = {
    0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 7, 8, 9, 10, 12, 14, 24
};
static const uint16_t OGCoreBrotliCopyBase[24] = {
    2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 18, 22, 30, 38, 54, 70, 102, 134, 198, 326, 582, 1094, 2118
};
static const uint8_t OGCoreBrotliCopyExtra[24] = {
    0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 7, 8, 9, 10, 24
};
static const uint8_t OGCoreBrotliInsertCell[11] = {0, 0, 0, 0, 8, 8, 0, 16, 8, 16, 16};
static const uint8_t OGCoreBrotliCopyCell[11] = {0, 8, 0, 8, 0, 8, 16, 0, 16, 8, 16};
static const uint8_t OGCoreBrotliWordBits[OGCoreBrotliWordMaximum + 1] = {
    0, 0, 0, 0, 10, 10, 11, 11, 10, 10, 10, 10, 10, 9, 9, 8, 7, 7, 8, 7, 7, 6, 6, 5, 5
};
static const uint8_t OGCoreBrotliLengthOrder[18] = {1, 2, 3, 4, 0, 5, 17, 6, 16, 7, 8, 9, 10, 11, 12, 13, 14, 15};
static const uint8_t OGCoreBrotliLengthPrefixBits[16] = {2, 2, 2, 3, 2, 2, 2, 4, 2, 2, 2, 3, 2, 2, 2, 4};
static const uint8_t OGCoreBrotliLengthPrefixValue[16] = {0, 4, 3, 2, 0, 4, 3, 1, 0, 4, 3, 2, 0, 4, 3, 5};

static uint8_t *OGCoreBrotliDictionary;
static uint32_t OGCoreBrotliWordOffsets[OGCoreBrotliWordMaximum + 2];
static pthread_once_t OGCoreBrotliDictionaryOnce = PTHREAD_ONCE_INIT;

static void OGCoreBrotliLoadDictionary(void)
{
    uLongf length = OGCoreBrotliDictionaryLength;
    uint8_t *dictionary = malloc(OGCoreBrotliDictionaryLength);
    if (!dictionary) return;
    if (uncompress(dictionary, &length, OGCoreBrotliPackedDictionary, OGCoreBrotliPackedDictionaryLength) != Z_OK ||
        length != OGCoreBrotliDictionaryLength) {
        free(dictionary);
        return;
    }
    for (unsigned size = 0; size <= OGCoreBrotliWordMaximum; size++)
        OGCoreBrotliWordOffsets[size + 1] = OGCoreBrotliWordOffsets[size] + (OGCoreBrotliWordBits[size] ? (uint32_t)size << OGCoreBrotliWordBits[size] : 0);
    OGCoreBrotliDictionary = dictionary;
}

static void OGCoreBrotliRefill(OGCoreBrotliBits *bits)
{
    while (bits->available <= 56) {
        if (bits->position < bits->length) bits->window |= (uint64_t)bits->input[bits->position] << bits->available;
        else if (bits->position >= bits->length + 8) {
            bits->failed = 1;
            return;
        }
        bits->position++;
        bits->available += 8;
    }
}

static uint32_t OGCoreBrotliTake(OGCoreBrotliBits *bits, unsigned count)
{
    uint32_t value;
    if (!count) return 0;
    if (bits->available < count) OGCoreBrotliRefill(bits);
    value = (uint32_t)(bits->window & (((uint64_t)1 << count) - 1));
    bits->window >>= count;
    bits->available -= count;
    return value;
}

static uint32_t OGCoreBrotliPeek(OGCoreBrotliBits *bits, unsigned count)
{
    if (bits->available < count) OGCoreBrotliRefill(bits);
    return (uint32_t)(bits->window & (((uint64_t)1 << count) - 1));
}

static int OGCoreBrotliExhausted(const OGCoreBrotliBits *bits)
{
    return bits->failed || bits->position > bits->length + bits->available / 8;
}

static void OGCoreBrotliAlign(OGCoreBrotliBits *bits)
{
    unsigned extra = bits->available & 7;
    if (extra && OGCoreBrotliTake(bits, extra)) bits->failed = 1;
}

static void OGCoreBrotliCodeRelease(OGCoreBrotliCode *code)
{
    free(code->symbols);
    memset(code, 0, sizeof(*code));
}

static int OGCoreBrotliCodeBuild(OGCoreBrotliCode *code, const uint8_t *lengths, size_t alphabet)
{
    uint16_t offsets[OGCoreBrotliMaximumBits + 2];
    size_t used = 0;
    uint32_t space = 0;
    memset(code, 0, sizeof(*code));
    for (size_t i = 0; i < alphabet; i++) {
        if (!lengths[i]) continue;
        code->counts[lengths[i]]++;
        code->single = (uint16_t)i;
        space += 32768U >> lengths[i];
        used++;
    }
    if (!used) return 0;
    if (used == 1) {
        code->trivial = 1;
        return 1;
    }
    if (space != 32768U) return 0;
    code->symbols = malloc(used * sizeof(uint16_t));
    if (!code->symbols) return 0;
    offsets[1] = 0;
    for (unsigned size = 1; size <= OGCoreBrotliMaximumBits; size++) offsets[size + 1] = (uint16_t)(offsets[size] + code->counts[size]);
    for (size_t i = 0; i < alphabet; i++) {
        if (lengths[i]) code->symbols[offsets[lengths[i]]++] = (uint16_t)i;
    }
    return 1;
}

static uint32_t OGCoreBrotliSymbol(OGCoreBrotliBits *bits, const OGCoreBrotliCode *code)
{
    int32_t value = 0, first = 0, index = 0;
    if (code->trivial) return code->single;
    for (unsigned size = 1; size <= OGCoreBrotliMaximumBits; size++) {
        int32_t count = code->counts[size];
        value |= (int32_t)OGCoreBrotliTake(bits, 1);
        if (value - count < first) return code->symbols[index + (value - first)];
        index += count;
        first += count;
        first <<= 1;
        value <<= 1;
    }
    bits->failed = 1;
    return 0;
}

static int OGCoreBrotliReadSimpleCode(OGCoreBrotliBits *bits, OGCoreBrotliCode *code, size_t alphabet, uint8_t *lengths)
{
    unsigned width = 0, count = OGCoreBrotliTake(bits, 2) + 1;
    uint16_t symbols[4];
    while (((size_t)1 << width) < alphabet) width++;
    for (unsigned i = 0; i < count; i++) {
        symbols[i] = (uint16_t)OGCoreBrotliTake(bits, width);
        if (symbols[i] >= alphabet) return 0;
        for (unsigned j = 0; j < i; j++) {
            if (symbols[j] == symbols[i]) return 0;
        }
    }
    memset(lengths, 0, alphabet);
    if (count == 1) {
        memset(code, 0, sizeof(*code));
        code->trivial = 1;
        code->single = symbols[0];
        return 1;
    }
    if (count == 2) {
        lengths[symbols[0]] = lengths[symbols[1]] = 1;
    } else if (count == 3) {
        lengths[symbols[0]] = 1;
        lengths[symbols[1]] = lengths[symbols[2]] = 2;
    } else if (OGCoreBrotliTake(bits, 1)) {
        lengths[symbols[0]] = 1;
        lengths[symbols[1]] = 2;
        lengths[symbols[2]] = lengths[symbols[3]] = 3;
    } else {
        lengths[symbols[0]] = lengths[symbols[1]] = lengths[symbols[2]] = lengths[symbols[3]] = 2;
    }
    return OGCoreBrotliCodeBuild(code, lengths, alphabet);
}

static int OGCoreBrotliReadCode(OGCoreBrotliBits *bits, OGCoreBrotliCode *code, size_t alphabet)
{
    uint8_t *lengths = calloc(1, alphabet);
    uint8_t lengthLengths[18] = {0};
    OGCoreBrotliCode lengthCode;
    unsigned skip, used = 0;
    int32_t space = 32;
    uint32_t symbolSpace = 32768, previous = 8, repeat = 0, repeatLength = 0;
    size_t index = 0;
    int built = 0;
    memset(&lengthCode, 0, sizeof(lengthCode));
    if (!lengths) return 0;
    skip = OGCoreBrotliTake(bits, 2);
    if (skip == 1) {
        built = OGCoreBrotliReadSimpleCode(bits, code, alphabet, lengths);
        free(lengths);
        return built && !bits->failed;
    }
    for (unsigned i = skip; i < 18 && space > 0; i++) {
        uint32_t prefix = OGCoreBrotliPeek(bits, 4);
        uint8_t value = OGCoreBrotliLengthPrefixValue[prefix];
        OGCoreBrotliTake(bits, OGCoreBrotliLengthPrefixBits[prefix]);
        lengthLengths[OGCoreBrotliLengthOrder[i]] = value;
        if (value) {
            space -= 32 >> value;
            used++;
        }
    }
    if (bits->failed || (used != 1 && space != 0)) goto done;
    if (used == 1) {
        for (unsigned i = 0; i < 18; i++) {
            if (lengthLengths[i]) {
                lengthCode.trivial = 1;
                lengthCode.single = (uint16_t)i;
            }
        }
    } else if (!OGCoreBrotliCodeBuild(&lengthCode, lengthLengths, 18)) goto done;
    while (index < alphabet && symbolSpace > 0 && !bits->failed) {
        uint32_t value = OGCoreBrotliSymbol(bits, &lengthCode);
        if (value < 16) {
            lengths[index++] = (uint8_t)value;
            repeat = 0;
            if (value) {
                previous = value;
                symbolSpace -= 32768U >> value;
            }
        } else {
            unsigned extra = value == 16 ? 2 : 3;
            uint32_t fresh = value == 16 ? previous : 0, before, delta;
            if (repeatLength != fresh) {
                repeat = 0;
                repeatLength = fresh;
            }
            before = repeat;
            if (repeat) repeat = (repeat - 2) << extra;
            repeat += OGCoreBrotliTake(bits, extra) + 3;
            delta = repeat - before;
            if (index + delta > alphabet) goto done;
            memset(lengths + index, (int)repeatLength, delta);
            index += delta;
            if (repeatLength) {
                if ((delta << (15 - repeatLength)) > symbolSpace) goto done;
                symbolSpace -= delta << (15 - repeatLength);
            }
        }
    }
    if (bits->failed || symbolSpace != 0) goto done;
    built = OGCoreBrotliCodeBuild(code, lengths, alphabet);
done:
    OGCoreBrotliCodeRelease(&lengthCode);
    free(lengths);
    return built;
}

static uint32_t OGCoreBrotliReadCount256(OGCoreBrotliBits *bits)
{
    unsigned width;
    if (!OGCoreBrotliTake(bits, 1)) return 1;
    width = OGCoreBrotliTake(bits, 3);
    return (1U << width) + OGCoreBrotliTake(bits, width) + 1;
}

static uint32_t OGCoreBrotliReadBlockLength(OGCoreBrotliBits *bits, const OGCoreBrotliCode *code)
{
    uint32_t symbol = OGCoreBrotliSymbol(bits, code);
    if (symbol >= OGCoreBrotliCountAlphabet) {
        bits->failed = 1;
        return 0;
    }
    return OGCoreBrotliCountBase[symbol] + OGCoreBrotliTake(bits, OGCoreBrotliCountExtra[symbol]);
}

static int OGCoreBrotliReadBlocks(OGCoreBrotliBits *bits, OGCoreBrotliBlocks *blocks)
{
    memset(blocks, 0, sizeof(*blocks));
    blocks->types = OGCoreBrotliReadCount256(bits);
    blocks->previous = 1;
    blocks->remaining = 1U << 24;
    if (blocks->types < 2) return !bits->failed;
    if (!OGCoreBrotliReadCode(bits, &blocks->typeCode, blocks->types + 2) ||
        !OGCoreBrotliReadCode(bits, &blocks->countCode, OGCoreBrotliCountAlphabet)) return 0;
    blocks->remaining = OGCoreBrotliReadBlockLength(bits, &blocks->countCode);
    return !bits->failed;
}

static void OGCoreBrotliSwitch(OGCoreBrotliBits *bits, OGCoreBrotliBlocks *blocks)
{
    uint32_t symbol, next;
    if (blocks->types < 2) {
        blocks->remaining = 1U << 24;
        return;
    }
    symbol = OGCoreBrotliSymbol(bits, &blocks->typeCode);
    if (symbol == 0) next = blocks->previous;
    else if (symbol == 1) next = blocks->current + 1;
    else next = symbol - 2;
    if (next >= blocks->types) next -= blocks->types;
    if (next >= blocks->types) {
        bits->failed = 1;
        return;
    }
    blocks->previous = blocks->current;
    blocks->current = next;
    blocks->remaining = OGCoreBrotliReadBlockLength(bits, &blocks->countCode);
}

static int OGCoreBrotliReadContextMap(OGCoreBrotliBits *bits, uint8_t *map, size_t size, uint32_t *trees)
{
    OGCoreBrotliCode code;
    uint32_t runMaximum = 0;
    size_t index = 0;
    *trees = OGCoreBrotliReadCount256(bits);
    memset(map, 0, size);
    if (*trees < 2) return !bits->failed;
    if (OGCoreBrotliTake(bits, 1)) runMaximum = OGCoreBrotliTake(bits, 4) + 1;
    if (!OGCoreBrotliReadCode(bits, &code, *trees + runMaximum)) return 0;
    while (index < size && !bits->failed) {
        uint32_t symbol = OGCoreBrotliSymbol(bits, &code);
        if (symbol == 0) {
            map[index++] = 0;
        } else if (symbol <= runMaximum) {
            uint32_t run = (1U << symbol) + OGCoreBrotliTake(bits, symbol);
            if (index + run > size) {
                bits->failed = 1;
                break;
            }
            index += run;
        } else {
            map[index++] = (uint8_t)(symbol - runMaximum);
        }
    }
    OGCoreBrotliCodeRelease(&code);
    if (bits->failed) return 0;
    if (OGCoreBrotliTake(bits, 1)) {
        uint8_t order[256];
        for (unsigned i = 0; i < 256; i++) order[i] = (uint8_t)i;
        for (size_t i = 0; i < size; i++) {
            uint8_t position = map[i], value = order[position];
            map[i] = value;
            memmove(order + 1, order, position);
            order[0] = value;
        }
    }
    return !bits->failed;
}

static uint32_t OGCoreBrotliContext(unsigned mode, uint8_t last, uint8_t earlier)
{
    static const uint8_t ranks[8] = {0, 1, 16, 64, 128, 192, 240, 255};
    unsigned first = 0, second = 0;
    if (mode == 0) return last & 0x3f;
    if (mode == 1) return last >> 2;
    if (mode == 2) return OGCoreBrotliTextContext[last] | OGCoreBrotliTextContext[256 + earlier];
    for (unsigned i = 1; i < 8; i++) {
        if (last >= ranks[i]) first = i;
        if (earlier >= ranks[i]) second = i;
    }
    return (first << 3) | second;
}

static size_t OGCoreBrotliTransformWord(uint8_t *out, size_t capacity, const uint8_t *word, size_t length, const OGCoreBrotliTransform *transform)
{
    size_t prefixLength = strlen(transform->prefix), suffixLength = strlen(transform->suffix), produced = 0;
    unsigned operation = transform->operation;
    uint8_t *body;
    if (operation >= 12) {
        size_t omitted = operation - 11;
        if (omitted > length) omitted = length;
        word += omitted;
        length -= omitted;
    } else if (operation >= 1 && operation <= 9) {
        length = operation > length ? 0 : length - operation;
    }
    if (prefixLength + length + suffixLength > capacity) return (size_t)-1;
    memcpy(out, transform->prefix, prefixLength);
    produced = prefixLength;
    body = out + produced;
    memcpy(body, word, length);
    produced += length;
    if (operation == 10 || operation == 11) {
        size_t offset = 0;
        while (offset < length) {
            size_t step;
            if (body[offset] < 0xc0) {
                if (body[offset] >= 'a' && body[offset] <= 'z') body[offset] ^= 32;
                step = 1;
            } else if (body[offset] < 0xe0) {
                if (offset + 1 < length) body[offset + 1] ^= 32;
                step = 2;
            } else {
                if (offset + 2 < length) body[offset + 2] ^= 5;
                step = 3;
            }
            offset += step;
            if (operation == 10) break;
        }
    }
    memcpy(out + produced, transform->suffix, suffixLength);
    return produced + suffixLength;
}

typedef struct {
    OGCoreBrotliBlocks literals;
    OGCoreBrotliBlocks commands;
    OGCoreBrotliBlocks distances;
    uint8_t modes[OGCoreBrotliTypeLimit];
    uint8_t *literalMap;
    uint8_t *distanceMap;
    OGCoreBrotliCode *literalCodes;
    OGCoreBrotliCode *commandCodes;
    OGCoreBrotliCode *distanceCodes;
    uint32_t literalTrees;
    uint32_t distanceTrees;
} OGCoreBrotliBlock;

static void OGCoreBrotliBlockRelease(OGCoreBrotliBlock *block)
{
    OGCoreBrotliCodeRelease(&block->literals.typeCode);
    OGCoreBrotliCodeRelease(&block->literals.countCode);
    OGCoreBrotliCodeRelease(&block->commands.typeCode);
    OGCoreBrotliCodeRelease(&block->commands.countCode);
    OGCoreBrotliCodeRelease(&block->distances.typeCode);
    OGCoreBrotliCodeRelease(&block->distances.countCode);
    for (uint32_t i = 0; block->literalCodes && i < block->literalTrees; i++) OGCoreBrotliCodeRelease(&block->literalCodes[i]);
    for (uint32_t i = 0; block->commandCodes && i < block->commands.types; i++) OGCoreBrotliCodeRelease(&block->commandCodes[i]);
    for (uint32_t i = 0; block->distanceCodes && i < block->distanceTrees; i++) OGCoreBrotliCodeRelease(&block->distanceCodes[i]);
    free(block->literalCodes);
    free(block->commandCodes);
    free(block->distanceCodes);
    free(block->literalMap);
    free(block->distanceMap);
    memset(block, 0, sizeof(*block));
}

static int OGCoreBrotliReadCodes(OGCoreBrotliBits *bits, OGCoreBrotliCode **codes, uint32_t count, size_t alphabet)
{
    *codes = calloc(count, sizeof(OGCoreBrotliCode));
    if (!*codes) return 0;
    for (uint32_t i = 0; i < count; i++) {
        if (!OGCoreBrotliReadCode(bits, &(*codes)[i], alphabet)) return 0;
    }
    return 1;
}

int OGCoreBrotliDecode(const uint8_t *input, size_t inputLength, uint8_t *output, size_t outputLength)
{
    OGCoreBrotliBits bits = {input, inputLength, 0, 0, 0, 0};
    OGCoreBrotliBlock block;
    uint32_t ring[4] = {16, 15, 11, 4};
    unsigned ringIndex = 0, windowBits;
    size_t position = 0, windowLimit;
    int last = 0, decoded = 0;
    memset(&block, 0, sizeof(block));
    pthread_once(&OGCoreBrotliDictionaryOnce, OGCoreBrotliLoadDictionary);
    if (!OGCoreBrotliDictionary) return 0;
    if (!OGCoreBrotliTake(&bits, 1)) windowBits = 16;
    else {
        unsigned value = OGCoreBrotliTake(&bits, 3);
        if (value) windowBits = 17 + value;
        else {
            value = OGCoreBrotliTake(&bits, 3);
            if (value == 1) return 0;
            windowBits = value ? 8 + value : 17;
        }
    }
    windowLimit = ((size_t)1 << windowBits) - 16;
    while (!last) {
        unsigned nibbles, postfix;
        uint32_t direct, distanceAlphabet;
        size_t remaining = 0;
        OGCoreBrotliBlockRelease(&block);
        last = (int)OGCoreBrotliTake(&bits, 1);
        if (last && OGCoreBrotliTake(&bits, 1)) break;
        nibbles = OGCoreBrotliTake(&bits, 2);
        if (nibbles == 3) {
            unsigned skipBytes;
            size_t skip = 0;
            if (OGCoreBrotliTake(&bits, 1)) goto done;
            skipBytes = OGCoreBrotliTake(&bits, 2);
            for (unsigned i = 0; i < skipBytes; i++) {
                uint32_t byte = OGCoreBrotliTake(&bits, 8);
                if (i + 1 == skipBytes && skipBytes > 1 && !byte) goto done;
                skip |= (size_t)byte << (8 * i);
            }
            if (skipBytes) skip++;
            OGCoreBrotliAlign(&bits);
            for (size_t i = 0; i < skip && !bits.failed; i++) OGCoreBrotliTake(&bits, 8);
            if (OGCoreBrotliExhausted(&bits)) goto done;
            continue;
        }
        nibbles += 4;
        for (unsigned i = 0; i < nibbles; i++) {
            uint32_t nibble = OGCoreBrotliTake(&bits, 4);
            if (i + 1 == nibbles && nibbles > 4 && !nibble) goto done;
            remaining |= (size_t)nibble << (4 * i);
        }
        remaining++;
        if (bits.failed || remaining > outputLength - position) goto done;
        if (!last && OGCoreBrotliTake(&bits, 1)) {
            OGCoreBrotliAlign(&bits);
            for (size_t i = 0; i < remaining; i++) output[position++] = (uint8_t)OGCoreBrotliTake(&bits, 8);
            if (OGCoreBrotliExhausted(&bits)) goto done;
            continue;
        }
        if (!OGCoreBrotliReadBlocks(&bits, &block.literals) || !OGCoreBrotliReadBlocks(&bits, &block.commands) ||
            !OGCoreBrotliReadBlocks(&bits, &block.distances)) goto done;
        postfix = OGCoreBrotliTake(&bits, 2);
        direct = OGCoreBrotliTake(&bits, 4) << postfix;
        distanceAlphabet = 16 + direct + (48U << postfix);
        for (uint32_t i = 0; i < block.literals.types; i++) block.modes[i] = (uint8_t)OGCoreBrotliTake(&bits, 2);
        block.literalMap = malloc((size_t)block.literals.types * 64);
        block.distanceMap = malloc((size_t)block.distances.types * 4);
        if (!block.literalMap || !block.distanceMap ||
            !OGCoreBrotliReadContextMap(&bits, block.literalMap, (size_t)block.literals.types * 64, &block.literalTrees) ||
            !OGCoreBrotliReadContextMap(&bits, block.distanceMap, (size_t)block.distances.types * 4, &block.distanceTrees) ||
            !OGCoreBrotliReadCodes(&bits, &block.literalCodes, block.literalTrees, OGCoreBrotliLiteralAlphabet) ||
            !OGCoreBrotliReadCodes(&bits, &block.commandCodes, block.commands.types, OGCoreBrotliCommandAlphabet) ||
            !OGCoreBrotliReadCodes(&bits, &block.distanceCodes, block.distanceTrees, distanceAlphabet)) goto done;
        for (size_t i = 0; i < (size_t)block.literals.types * 64; i++) {
            if (block.literalMap[i] >= block.literalTrees) goto done;
        }
        for (size_t i = 0; i < (size_t)block.distances.types * 4; i++) {
            if (block.distanceMap[i] >= block.distanceTrees) goto done;
        }
        while (remaining) {
            uint32_t command, insertCode, copyCode, cell;
            size_t insertLength, copyLength, distance, reach;
            int implicit;
            if (!block.commands.remaining) OGCoreBrotliSwitch(&bits, &block.commands);
            block.commands.remaining--;
            command = OGCoreBrotliSymbol(&bits, &block.commandCodes[block.commands.current]);
            if (bits.failed || command >= OGCoreBrotliCommandAlphabet) goto done;
            cell = command >> 6;
            implicit = cell < 2;
            insertCode = OGCoreBrotliInsertCell[cell] + ((command >> 3) & 7);
            copyCode = OGCoreBrotliCopyCell[cell] + (command & 7);
            insertLength = OGCoreBrotliInsertBase[insertCode] + OGCoreBrotliTake(&bits, OGCoreBrotliInsertExtra[insertCode]);
            copyLength = OGCoreBrotliCopyBase[copyCode] + OGCoreBrotliTake(&bits, OGCoreBrotliCopyExtra[copyCode]);
            if (bits.failed || insertLength > remaining) goto done;
            for (size_t i = 0; i < insertLength; i++) {
                uint8_t previous = position ? output[position - 1] : 0, earlier = position > 1 ? output[position - 2] : 0;
                uint32_t context, tree;
                if (!block.literals.remaining) OGCoreBrotliSwitch(&bits, &block.literals);
                block.literals.remaining--;
                context = OGCoreBrotliContext(block.modes[block.literals.current], previous, earlier);
                tree = block.literalMap[block.literals.current * 64 + context];
                output[position++] = (uint8_t)OGCoreBrotliSymbol(&bits, &block.literalCodes[tree]);
            }
            remaining -= insertLength;
            if (bits.failed) goto done;
            if (!remaining) break;
            if (implicit) {
                distance = ring[(ringIndex + 3) & 3];
            } else {
                uint32_t code, tree;
                if (!block.distances.remaining) OGCoreBrotliSwitch(&bits, &block.distances);
                block.distances.remaining--;
                tree = block.distanceMap[block.distances.current * 4 + (copyLength > 4 ? 3 : copyLength - 2)];
                code = OGCoreBrotliSymbol(&bits, &block.distanceCodes[tree]);
                if (bits.failed) goto done;
                if (code < 16) {
                    static const uint8_t slot[16] = {3, 2, 1, 0, 3, 3, 3, 3, 3, 3, 2, 2, 2, 2, 2, 2};
                    static const int8_t shift[16] = {0, 0, 0, 0, -1, 1, -2, 2, -3, 3, -1, 1, -2, 2, -3, 3};
                    int64_t value = (int64_t)ring[(ringIndex + slot[code]) & 3] + shift[code];
                    if (value <= 0) goto done;
                    distance = (size_t)value;
                } else if (code < 16 + direct) {
                    distance = code - 15;
                } else {
                    uint32_t reduced = code - direct - 16;
                    unsigned extra = 1 + (reduced >> (postfix + 1));
                    uint32_t high = reduced >> postfix, low = reduced & ((1U << postfix) - 1);
                    size_t offset = ((size_t)(2 + (high & 1)) << extra) - 4;
                    distance = ((offset + OGCoreBrotliTake(&bits, extra)) << postfix) + low + direct + 1;
                }
                if (bits.failed) goto done;
                reach = position < windowLimit ? position : windowLimit;
                if (code && distance <= reach) {
                    ring[ringIndex & 3] = (uint32_t)distance;
                    ringIndex++;
                }
            }
            reach = position < windowLimit ? position : windowLimit;
            if (distance <= reach) {
                if (copyLength > remaining) goto done;
                for (size_t i = 0; i < copyLength; i++, position++) output[position] = output[position - distance];
                remaining -= copyLength;
            } else {
                size_t identifier = distance - reach - 1, word, transform, produced;
                unsigned wordBits;
                if (copyLength < OGCoreBrotliWordMinimum || copyLength > OGCoreBrotliWordMaximum) goto done;
                wordBits = OGCoreBrotliWordBits[copyLength];
                word = identifier & (((size_t)1 << wordBits) - 1);
                transform = identifier >> wordBits;
                if (transform >= sizeof(OGCoreBrotliTransforms) / sizeof(OGCoreBrotliTransforms[0])) goto done;
                produced = OGCoreBrotliTransformWord(output + position, remaining,
                                                     OGCoreBrotliDictionary + OGCoreBrotliWordOffsets[copyLength] + word * copyLength,
                                                     copyLength, &OGCoreBrotliTransforms[transform]);
                if (produced == (size_t)-1) goto done;
                position += produced;
                remaining -= produced;
            }
        }
        if (OGCoreBrotliExhausted(&bits)) goto done;
    }
    decoded = !OGCoreBrotliExhausted(&bits) && position == outputLength;
done:
    OGCoreBrotliBlockRelease(&block);
    return decoded;
}
