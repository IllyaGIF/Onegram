#ifndef OG_CORE_HPACK_H
#define OG_CORE_HPACK_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct OGCoreHPACKDecoder OGCoreHPACKDecoder;

typedef int (*OGCoreHPACKHeaderCallback)(void *context, const char *name, size_t nameLength, const char *value, size_t valueLength);

OGCoreHPACKDecoder *OGCoreHPACKDecoderCreate(size_t maximumTableSize);
void OGCoreHPACKDecoderDestroy(OGCoreHPACKDecoder *decoder);
int OGCoreHPACKDecode(OGCoreHPACKDecoder *decoder, const uint8_t *block, size_t length, OGCoreHPACKHeaderCallback callback, void *context);

size_t OGCoreHPACKEncodeField(uint8_t *out, size_t capacity, const char *name, size_t nameLength, const char *value, size_t valueLength);
size_t OGCoreHuffmanEncodedLength(const char *text, size_t length);
int OGCoreHuffmanDecode(const uint8_t *bytes, size_t length, char *out, size_t capacity, size_t *written);

#ifdef __cplusplus
}
#endif

#endif
