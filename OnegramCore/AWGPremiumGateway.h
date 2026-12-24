#ifndef AWG_PREMIUM_GATEWAY_H
#define AWG_PREMIUM_GATEWAY_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    uint8_t key[32];
    uint8_t iv[32];
} AWGPremiumSession;

extern const char AWGPremiumGatewayKey[];

char *AWGPremiumSeal(const char *publicKey, const uint8_t *payload, size_t length, AWGPremiumSession *session);
uint8_t *AWGPremiumOpen(const AWGPremiumSession *session, const uint8_t *sealed, size_t length, size_t *openedLength);
void AWGPremiumForget(AWGPremiumSession *session);

#ifdef __cplusplus
}
#endif

#endif
