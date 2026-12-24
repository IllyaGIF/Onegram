#include "OGCoreHPACK.h"

#include <pthread.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    uint32_t code;
    uint8_t bits;
} OGCoreHuffmanCode;

static const OGCoreHuffmanCode OGCoreHuffmanCodes[257] = {
    {0x00001ff8u, 13},
    {0x007fffd8u, 23},
    {0x0fffffe2u, 28},
    {0x0fffffe3u, 28},
    {0x0fffffe4u, 28},
    {0x0fffffe5u, 28},
    {0x0fffffe6u, 28},
    {0x0fffffe7u, 28},
    {0x0fffffe8u, 28},
    {0x00ffffeau, 24},
    {0x3ffffffcu, 30},
    {0x0fffffe9u, 28},
    {0x0fffffeau, 28},
    {0x3ffffffdu, 30},
    {0x0fffffebu, 28},
    {0x0fffffecu, 28},
    {0x0fffffedu, 28},
    {0x0fffffeeu, 28},
    {0x0fffffefu, 28},
    {0x0ffffff0u, 28},
    {0x0ffffff1u, 28},
    {0x0ffffff2u, 28},
    {0x3ffffffeu, 30},
    {0x0ffffff3u, 28},
    {0x0ffffff4u, 28},
    {0x0ffffff5u, 28},
    {0x0ffffff6u, 28},
    {0x0ffffff7u, 28},
    {0x0ffffff8u, 28},
    {0x0ffffff9u, 28},
    {0x0ffffffau, 28},
    {0x0ffffffbu, 28},
    {0x00000014u, 6},
    {0x000003f8u, 10},
    {0x000003f9u, 10},
    {0x00000ffau, 12},
    {0x00001ff9u, 13},
    {0x00000015u, 6},
    {0x000000f8u, 8},
    {0x000007fau, 11},
    {0x000003fau, 10},
    {0x000003fbu, 10},
    {0x000000f9u, 8},
    {0x000007fbu, 11},
    {0x000000fau, 8},
    {0x00000016u, 6},
    {0x00000017u, 6},
    {0x00000018u, 6},
    {0x00000000u, 5},
    {0x00000001u, 5},
    {0x00000002u, 5},
    {0x00000019u, 6},
    {0x0000001au, 6},
    {0x0000001bu, 6},
    {0x0000001cu, 6},
    {0x0000001du, 6},
    {0x0000001eu, 6},
    {0x0000001fu, 6},
    {0x0000005cu, 7},
    {0x000000fbu, 8},
    {0x00007ffcu, 15},
    {0x00000020u, 6},
    {0x00000ffbu, 12},
    {0x000003fcu, 10},
    {0x00001ffau, 13},
    {0x00000021u, 6},
    {0x0000005du, 7},
    {0x0000005eu, 7},
    {0x0000005fu, 7},
    {0x00000060u, 7},
    {0x00000061u, 7},
    {0x00000062u, 7},
    {0x00000063u, 7},
    {0x00000064u, 7},
    {0x00000065u, 7},
    {0x00000066u, 7},
    {0x00000067u, 7},
    {0x00000068u, 7},
    {0x00000069u, 7},
    {0x0000006au, 7},
    {0x0000006bu, 7},
    {0x0000006cu, 7},
    {0x0000006du, 7},
    {0x0000006eu, 7},
    {0x0000006fu, 7},
    {0x00000070u, 7},
    {0x00000071u, 7},
    {0x00000072u, 7},
    {0x000000fcu, 8},
    {0x00000073u, 7},
    {0x000000fdu, 8},
    {0x00001ffbu, 13},
    {0x0007fff0u, 19},
    {0x00001ffcu, 13},
    {0x00003ffcu, 14},
    {0x00000022u, 6},
    {0x00007ffdu, 15},
    {0x00000003u, 5},
    {0x00000023u, 6},
    {0x00000004u, 5},
    {0x00000024u, 6},
    {0x00000005u, 5},
    {0x00000025u, 6},
    {0x00000026u, 6},
    {0x00000027u, 6},
    {0x00000006u, 5},
    {0x00000074u, 7},
    {0x00000075u, 7},
    {0x00000028u, 6},
    {0x00000029u, 6},
    {0x0000002au, 6},
    {0x00000007u, 5},
    {0x0000002bu, 6},
    {0x00000076u, 7},
    {0x0000002cu, 6},
    {0x00000008u, 5},
    {0x00000009u, 5},
    {0x0000002du, 6},
    {0x00000077u, 7},
    {0x00000078u, 7},
    {0x00000079u, 7},
    {0x0000007au, 7},
    {0x0000007bu, 7},
    {0x00007ffeu, 15},
    {0x000007fcu, 11},
    {0x00003ffdu, 14},
    {0x00001ffdu, 13},
    {0x0ffffffcu, 28},
    {0x000fffe6u, 20},
    {0x003fffd2u, 22},
    {0x000fffe7u, 20},
    {0x000fffe8u, 20},
    {0x003fffd3u, 22},
    {0x003fffd4u, 22},
    {0x003fffd5u, 22},
    {0x007fffd9u, 23},
    {0x003fffd6u, 22},
    {0x007fffdau, 23},
    {0x007fffdbu, 23},
    {0x007fffdcu, 23},
    {0x007fffddu, 23},
    {0x007fffdeu, 23},
    {0x00ffffebu, 24},
    {0x007fffdfu, 23},
    {0x00ffffecu, 24},
    {0x00ffffedu, 24},
    {0x003fffd7u, 22},
    {0x007fffe0u, 23},
    {0x00ffffeeu, 24},
    {0x007fffe1u, 23},
    {0x007fffe2u, 23},
    {0x007fffe3u, 23},
    {0x007fffe4u, 23},
    {0x001fffdcu, 21},
    {0x003fffd8u, 22},
    {0x007fffe5u, 23},
    {0x003fffd9u, 22},
    {0x007fffe6u, 23},
    {0x007fffe7u, 23},
    {0x00ffffefu, 24},
    {0x003fffdau, 22},
    {0x001fffddu, 21},
    {0x000fffe9u, 20},
    {0x003fffdbu, 22},
    {0x003fffdcu, 22},
    {0x007fffe8u, 23},
    {0x007fffe9u, 23},
    {0x001fffdeu, 21},
    {0x007fffeau, 23},
    {0x003fffddu, 22},
    {0x003fffdeu, 22},
    {0x00fffff0u, 24},
    {0x001fffdfu, 21},
    {0x003fffdfu, 22},
    {0x007fffebu, 23},
    {0x007fffecu, 23},
    {0x001fffe0u, 21},
    {0x001fffe1u, 21},
    {0x003fffe0u, 22},
    {0x001fffe2u, 21},
    {0x007fffedu, 23},
    {0x003fffe1u, 22},
    {0x007fffeeu, 23},
    {0x007fffefu, 23},
    {0x000fffeau, 20},
    {0x003fffe2u, 22},
    {0x003fffe3u, 22},
    {0x003fffe4u, 22},
    {0x007ffff0u, 23},
    {0x003fffe5u, 22},
    {0x003fffe6u, 22},
    {0x007ffff1u, 23},
    {0x03ffffe0u, 26},
    {0x03ffffe1u, 26},
    {0x000fffebu, 20},
    {0x0007fff1u, 19},
    {0x003fffe7u, 22},
    {0x007ffff2u, 23},
    {0x003fffe8u, 22},
    {0x01ffffecu, 25},
    {0x03ffffe2u, 26},
    {0x03ffffe3u, 26},
    {0x03ffffe4u, 26},
    {0x07ffffdeu, 27},
    {0x07ffffdfu, 27},
    {0x03ffffe5u, 26},
    {0x00fffff1u, 24},
    {0x01ffffedu, 25},
    {0x0007fff2u, 19},
    {0x001fffe3u, 21},
    {0x03ffffe6u, 26},
    {0x07ffffe0u, 27},
    {0x07ffffe1u, 27},
    {0x03ffffe7u, 26},
    {0x07ffffe2u, 27},
    {0x00fffff2u, 24},
    {0x001fffe4u, 21},
    {0x001fffe5u, 21},
    {0x03ffffe8u, 26},
    {0x03ffffe9u, 26},
    {0x0ffffffdu, 28},
    {0x07ffffe3u, 27},
    {0x07ffffe4u, 27},
    {0x07ffffe5u, 27},
    {0x000fffecu, 20},
    {0x00fffff3u, 24},
    {0x000fffedu, 20},
    {0x001fffe6u, 21},
    {0x003fffe9u, 22},
    {0x001fffe7u, 21},
    {0x001fffe8u, 21},
    {0x007ffff3u, 23},
    {0x003fffeau, 22},
    {0x003fffebu, 22},
    {0x01ffffeeu, 25},
    {0x01ffffefu, 25},
    {0x00fffff4u, 24},
    {0x00fffff5u, 24},
    {0x03ffffeau, 26},
    {0x007ffff4u, 23},
    {0x03ffffebu, 26},
    {0x07ffffe6u, 27},
    {0x03ffffecu, 26},
    {0x03ffffedu, 26},
    {0x07ffffe7u, 27},
    {0x07ffffe8u, 27},
    {0x07ffffe9u, 27},
    {0x07ffffeau, 27},
    {0x07ffffebu, 27},
    {0x0ffffffeu, 28},
    {0x07ffffecu, 27},
    {0x07ffffedu, 27},
    {0x07ffffeeu, 27},
    {0x07ffffefu, 27},
    {0x07fffff0u, 27},
    {0x03ffffeeu, 26},
    {0x3fffffffu, 30}
};

typedef struct {
    const char *name;
    const char *value;
} OGCoreStaticHeader;

static const OGCoreStaticHeader OGCoreStaticTable[61] = {
    {":authority", ""},
    {":method", "GET"},
    {":method", "POST"},
    {":path", "/"},
    {":path", "/index.html"},
    {":scheme", "http"},
    {":scheme", "https"},
    {":status", "200"},
    {":status", "204"},
    {":status", "206"},
    {":status", "304"},
    {":status", "400"},
    {":status", "404"},
    {":status", "500"},
    {"accept-charset", ""},
    {"accept-encoding", "gzip, deflate"},
    {"accept-language", ""},
    {"accept-ranges", ""},
    {"accept", ""},
    {"access-control-allow-origin", ""},
    {"age", ""},
    {"allow", ""},
    {"authorization", ""},
    {"cache-control", ""},
    {"content-disposition", ""},
    {"content-encoding", ""},
    {"content-language", ""},
    {"content-length", ""},
    {"content-location", ""},
    {"content-range", ""},
    {"content-type", ""},
    {"cookie", ""},
    {"date", ""},
    {"etag", ""},
    {"expect", ""},
    {"expires", ""},
    {"from", ""},
    {"host", ""},
    {"if-match", ""},
    {"if-modified-since", ""},
    {"if-none-match", ""},
    {"if-range", ""},
    {"if-unmodified-since", ""},
    {"last-modified", ""},
    {"link", ""},
    {"location", ""},
    {"max-forwards", ""},
    {"proxy-authenticate", ""},
    {"proxy-authorization", ""},
    {"range", ""},
    {"referer", ""},
    {"refresh", ""},
    {"retry-after", ""},
    {"server", ""},
    {"set-cookie", ""},
    {"strict-transport-security", ""},
    {"transfer-encoding", ""},
    {"user-agent", ""},
    {"vary", ""},
    {"via", ""},
    {"www-authenticate", ""}
};

typedef struct {
    char *name;
    size_t nameLength;
    char *value;
    size_t valueLength;
} OGCoreHPACKEntry;

struct OGCoreHPACKDecoder {
    OGCoreHPACKEntry *entries;
    size_t count;
    size_t capacity;
    size_t size;
    size_t maximumSize;
    size_t settingsMaximumSize;
};

enum {
    OGCoreHuffmanNodeCapacity = 513,
    OGCoreHPACKEntryOverhead = 32
};

static int16_t OGCoreHuffmanTree[OGCoreHuffmanNodeCapacity][2];
static pthread_once_t OGCoreHuffmanTreeOnce = PTHREAD_ONCE_INIT;

static void OGCoreHuffmanBuildTree(void)
{
    int nodes = 1;
    memset(OGCoreHuffmanTree, 0, sizeof(OGCoreHuffmanTree));
    for (int symbol = 0; symbol < 257; symbol++) {
        uint32_t code = OGCoreHuffmanCodes[symbol].code;
        int bits = OGCoreHuffmanCodes[symbol].bits;
        int node = 0;
        for (int bit = bits - 1; bit >= 0; bit--) {
            int branch = (int)((code >> bit) & 1);
            if (bit == 0) {
                OGCoreHuffmanTree[node][branch] = (int16_t)(-1 - symbol);
            } else {
                if (OGCoreHuffmanTree[node][branch] == 0) OGCoreHuffmanTree[node][branch] = (int16_t)nodes++;
                node = OGCoreHuffmanTree[node][branch];
            }
        }
    }
}

int OGCoreHuffmanDecode(const uint8_t *bytes, size_t length, char *out, size_t capacity, size_t *written)
{
    int node = 0;
    int depth = 0;
    int ones = 1;
    size_t count = 0;
    pthread_once(&OGCoreHuffmanTreeOnce, OGCoreHuffmanBuildTree);
    for (size_t i = 0; i < length; i++) {
        for (int bit = 7; bit >= 0; bit--) {
            int branch = (bytes[i] >> bit) & 1;
            int next = OGCoreHuffmanTree[node][branch];
            ones = ones && branch;
            depth++;
            if (next < 0) {
                int symbol = -1 - next;
                if (symbol == 256 || count >= capacity) return 0;
                out[count++] = (char)symbol;
                node = 0;
                depth = 0;
                ones = 1;
            } else if (next == 0) {
                return 0;
            } else {
                node = next;
            }
        }
    }
    if (depth > 7 || !ones) return 0;
    *written = count;
    return 1;
}

size_t OGCoreHuffmanEncodedLength(const char *text, size_t length)
{
    uint64_t bits = 0;
    for (size_t i = 0; i < length; i++) bits += OGCoreHuffmanCodes[(uint8_t)text[i]].bits;
    return (size_t)((bits + 7) / 8);
}

static size_t OGCoreHPACKEncodeInteger(uint8_t *out, size_t capacity, uint8_t prefix, int bits, size_t value)
{
    size_t limit = ((size_t)1 << bits) - 1;
    size_t n = 0;
    if (!capacity) return 0;
    if (value < limit) {
        out[n++] = (uint8_t)(prefix | value);
        return n;
    }
    out[n++] = (uint8_t)(prefix | limit);
    value -= limit;
    while (value >= 128) {
        if (n >= capacity) return 0;
        out[n++] = (uint8_t)((value & 127) | 128);
        value >>= 7;
    }
    if (n >= capacity) return 0;
    out[n++] = (uint8_t)value;
    return n;
}

static size_t OGCoreHPACKEncodeString(uint8_t *out, size_t capacity, const char *text, size_t length)
{
    size_t n = OGCoreHPACKEncodeInteger(out, capacity, 0, 7, length);
    if (!n || capacity - n < length) return 0;
    memcpy(out + n, text, length);
    return n + length;
}

size_t OGCoreHPACKEncodeField(uint8_t *out, size_t capacity, const char *name, size_t nameLength, const char *value, size_t valueLength)
{
    size_t n, part;
    if (!out || capacity < 1) return 0;
    out[0] = 0;
    n = 1;
    part = OGCoreHPACKEncodeString(out + n, capacity - n, name, nameLength);
    if (!part) return 0;
    n += part;
    part = OGCoreHPACKEncodeString(out + n, capacity - n, value, valueLength);
    if (!part && valueLength) return 0;
    if (!part) {
        if (n >= capacity) return 0;
        out[n] = 0;
        part = 1;
    }
    return n + part;
}

OGCoreHPACKDecoder *OGCoreHPACKDecoderCreate(size_t maximumTableSize)
{
    OGCoreHPACKDecoder *decoder = calloc(1, sizeof(*decoder));
    if (!decoder) return NULL;
    decoder->maximumSize = maximumTableSize;
    decoder->settingsMaximumSize = maximumTableSize;
    return decoder;
}

static void OGCoreHPACKEvict(OGCoreHPACKDecoder *decoder, size_t limit)
{
    while (decoder->count && decoder->size > limit) {
        OGCoreHPACKEntry *entry = &decoder->entries[decoder->count - 1];
        decoder->size -= entry->nameLength + entry->valueLength + OGCoreHPACKEntryOverhead;
        free(entry->name);
        free(entry->value);
        decoder->count--;
    }
}

void OGCoreHPACKDecoderDestroy(OGCoreHPACKDecoder *decoder)
{
    if (!decoder) return;
    OGCoreHPACKEvict(decoder, 0);
    free(decoder->entries);
    free(decoder);
}

static int OGCoreHPACKAdd(OGCoreHPACKDecoder *decoder, const char *name, size_t nameLength, const char *value, size_t valueLength)
{
    size_t entrySize = nameLength + valueLength + OGCoreHPACKEntryOverhead;
    OGCoreHPACKEntry entry;
    if (entrySize > decoder->maximumSize) {
        OGCoreHPACKEvict(decoder, 0);
        return 1;
    }
    OGCoreHPACKEvict(decoder, decoder->maximumSize - entrySize);
    if (decoder->count == decoder->capacity) {
        size_t capacity = decoder->capacity ? decoder->capacity * 2 : 16;
        OGCoreHPACKEntry *entries = realloc(decoder->entries, capacity * sizeof(*entries));
        if (!entries) return 0;
        decoder->entries = entries;
        decoder->capacity = capacity;
    }
    entry.name = malloc(nameLength + 1);
    entry.value = malloc(valueLength + 1);
    if (!entry.name || !entry.value) {
        free(entry.name);
        free(entry.value);
        return 0;
    }
    memcpy(entry.name, name, nameLength);
    entry.name[nameLength] = 0;
    memcpy(entry.value, value, valueLength);
    entry.value[valueLength] = 0;
    entry.nameLength = nameLength;
    entry.valueLength = valueLength;
    memmove(decoder->entries + 1, decoder->entries, decoder->count * sizeof(*decoder->entries));
    decoder->entries[0] = entry;
    decoder->count++;
    decoder->size += entrySize;
    return 1;
}

static int OGCoreHPACKLookup(OGCoreHPACKDecoder *decoder, size_t index, const char **name, size_t *nameLength, const char **value, size_t *valueLength)
{
    if (index == 0) return 0;
    if (index <= 61) {
        *name = OGCoreStaticTable[index - 1].name;
        *nameLength = strlen(*name);
        *value = OGCoreStaticTable[index - 1].value;
        *valueLength = strlen(*value);
        return 1;
    }
    index -= 62;
    if (index >= decoder->count) return 0;
    *name = decoder->entries[index].name;
    *nameLength = decoder->entries[index].nameLength;
    *value = decoder->entries[index].value;
    *valueLength = decoder->entries[index].valueLength;
    return 1;
}

static int OGCoreHPACKDecodeInteger(const uint8_t *block, size_t length, size_t *offset, int bits, size_t *value)
{
    size_t limit = ((size_t)1 << bits) - 1;
    size_t result;
    int shift = 0;
    if (*offset >= length) return 0;
    result = block[(*offset)++] & limit;
    if (result < limit) {
        *value = result;
        return 1;
    }
    for (;;) {
        uint8_t byte;
        if (*offset >= length || shift > 28) return 0;
        byte = block[(*offset)++];
        result += (size_t)(byte & 127) << shift;
        shift += 7;
        if (!(byte & 128)) break;
    }
    *value = result;
    return 1;
}

static int OGCoreHPACKDecodeString(const uint8_t *block, size_t length, size_t *offset, char **out, size_t *outLength)
{
    size_t stringLength;
    int huffman;
    if (*offset >= length) return 0;
    huffman = (block[*offset] & 128) != 0;
    if (!OGCoreHPACKDecodeInteger(block, length, offset, 7, &stringLength) || stringLength > length - *offset) return 0;
    if (huffman) {
        size_t capacity = stringLength * 8 / 5 + 1;
        *out = malloc(capacity + 1);
        if (!*out || !OGCoreHuffmanDecode(block + *offset, stringLength, *out, capacity, outLength)) {
            free(*out);
            *out = NULL;
            return 0;
        }
    } else {
        *out = malloc(stringLength + 1);
        if (!*out) return 0;
        memcpy(*out, block + *offset, stringLength);
        *outLength = stringLength;
    }
    (*out)[*outLength] = 0;
    *offset += stringLength;
    return 1;
}

int OGCoreHPACKDecode(OGCoreHPACKDecoder *decoder, const uint8_t *block, size_t length, OGCoreHPACKHeaderCallback callback, void *context)
{
    size_t offset = 0;
    int headerSeen = 0;
    while (offset < length) {
        uint8_t first = block[offset];
        if (first & 128) {
            size_t index;
            const char *name, *value;
            size_t nameLength, valueLength;
            if (!OGCoreHPACKDecodeInteger(block, length, &offset, 7, &index) ||
                !OGCoreHPACKLookup(decoder, index, &name, &nameLength, &value, &valueLength)) return 0;
            headerSeen = 1;
            if (callback && !callback(context, name, nameLength, value, valueLength)) return 0;
        } else if ((first & 224) == 32) {
            size_t size;
            if (headerSeen || !OGCoreHPACKDecodeInteger(block, length, &offset, 5, &size) || size > decoder->settingsMaximumSize) return 0;
            decoder->maximumSize = size;
            OGCoreHPACKEvict(decoder, size);
        } else {
            int incremental = (first & 192) == 64;
            int bits = incremental ? 6 : 4;
            size_t index;
            char *nameCopy = NULL, *value = NULL;
            const char *name = NULL;
            size_t nameLength = 0, valueLength = 0;
            int ok;
            if (!OGCoreHPACKDecodeInteger(block, length, &offset, bits, &index)) return 0;
            if (index) {
                const char *ignoredValue;
                size_t ignoredLength;
                if (!OGCoreHPACKLookup(decoder, index, &name, &nameLength, &ignoredValue, &ignoredLength)) return 0;
                nameCopy = malloc(nameLength + 1);
                if (!nameCopy) return 0;
                memcpy(nameCopy, name, nameLength);
                nameCopy[nameLength] = 0;
            } else if (!OGCoreHPACKDecodeString(block, length, &offset, &nameCopy, &nameLength)) {
                return 0;
            }
            if (!OGCoreHPACKDecodeString(block, length, &offset, &value, &valueLength)) {
                free(nameCopy);
                return 0;
            }
            headerSeen = 1;
            ok = (!callback || callback(context, nameCopy, nameLength, value, valueLength)) &&
                (!incremental || OGCoreHPACKAdd(decoder, nameCopy, nameLength, value, valueLength));
            free(nameCopy);
            free(value);
            if (!ok) return 0;
        }
    }
    return 1;
}
