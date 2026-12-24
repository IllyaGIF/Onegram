#ifndef OG_TURBO_H
#define OG_TURBO_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct OGTurbo OGTurbo;
typedef void (*OGTurboOutput)(const uint8_t *packet, size_t length, void *context);

OGTurbo *OGTurboCreate(int mtu, int window, const uint8_t *serverKey, OGTurboOutput output, void *context);
void OGTurboDestroy(OGTurbo *turbo);
void OGTurboInput(OGTurbo *turbo, const uint8_t *packet, size_t length);
int OGTurboUpdate(OGTurbo *turbo, int *waitMilliseconds);
short OGTurboLocalEvents(const OGTurbo *turbo);
int OGTurboPump(OGTurbo *turbo, int local, short revents);
int OGTurboReady(const OGTurbo *turbo);
void OGTurboKick(OGTurbo *turbo);
uint32_t OGTurboClock(void);

#ifdef __cplusplus
}
#endif

#endif
