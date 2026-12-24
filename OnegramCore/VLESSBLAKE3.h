#ifndef VLESS_BLAKE3_H
#define VLESS_BLAKE3_H

#include <stddef.h>
#include <stdint.h>

#define VL_BLAKE3_LEN 32

void VLBLAKE3Hash(const uint8_t *data, size_t length, uint8_t out[VL_BLAKE3_LEN]);
void VLBLAKE3DeriveKey(const uint8_t *context, size_t contextLength,
                       const uint8_t *material, size_t materialLength,
                       uint8_t out[VL_BLAKE3_LEN]);

#endif
