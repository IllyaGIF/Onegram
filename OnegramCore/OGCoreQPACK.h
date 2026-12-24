#ifndef OG_CORE_QPACK_H
#define OG_CORE_QPACK_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
    OGQPACKStaticTableSize = 99
};

typedef int (*OGQPACKHeaderCallback)(void *context, const char *name, const char *value);

size_t OGQPACKInteger(uint8_t *out, uint8_t prefix, int bits, uint64_t value);
int OGQPACKReadInteger(const uint8_t *bytes, size_t length, size_t *offset, int bits, uint64_t *value);
size_t OGQPACKLiteral(uint8_t *out, const char *name, const char *value);
size_t OGQPACKNameReference(uint8_t *out, unsigned index, const char *value);
size_t OGQPACKIndexed(uint8_t *out, unsigned index);
int OGQPACKReadString(const uint8_t *bytes, size_t length, size_t *offset, int bits, char *out, size_t capacity);
const char *OGQPACKStaticName(uint64_t index);
const char *OGQPACKStaticValue(uint64_t index);
int OGQPACKDecode(const uint8_t *block, size_t length, OGQPACKHeaderCallback callback, void *context);

#ifdef __cplusplus
}
#endif

#endif
