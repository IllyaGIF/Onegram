#ifndef OG_SIGNATURE_H
#define OG_SIGNATURE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
    OGSignatureKeyLength = 32,
    OGSignatureLength = 64
};

int OGSignatureVerify(const uint8_t publicKey[OGSignatureKeyLength], const uint8_t *message, size_t length, const uint8_t signature[OGSignatureLength]);

#ifdef __cplusplus
}
#endif

#endif
