#ifndef OG_CORE_BROTLI_H
#define OG_CORE_BROTLI_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

int OGCoreBrotliDecode(const uint8_t *input, size_t inputLength, uint8_t *output, size_t outputLength);

#ifdef __cplusplus
}
#endif

#endif
