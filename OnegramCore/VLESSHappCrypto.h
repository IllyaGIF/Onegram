#ifndef VLESS_HAPP_CRYPTO_H
#define VLESS_HAPP_CRYPTO_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

int VLHappEnvelopeGeneration(const char *path, const char **payload);
char *VLHappOpenEnvelope(int generation, const char *payload);

#ifdef __cplusplus
}
#endif

#endif
