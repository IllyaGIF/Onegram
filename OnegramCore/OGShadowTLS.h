#ifndef OG_SHADOW_TLS_H
#define OG_SHADOW_TLS_H

#include "OGCoreTLS.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    OGShadowTLSFailureNone = 0,
    OGShadowTLSFailureHandshake,
    OGShadowTLSFailureVersion,
    OGShadowTLSFailureIdentity,
    OGShadowTLSFailureMemory
} OGShadowTLSFailure;

typedef struct {
    const char *serverName;
    const char *password;
    OGCoreTLSProfile profile;
    const OGCoreTLSTrust *trust;
    int timeoutSeconds;
} OGShadowTLSOptions;

typedef struct OGShadowTLS OGShadowTLS;

OGShadowTLS *OGShadowTLSOpen(int fd, const OGShadowTLSOptions *options, OGCoreTLSReport *report, OGShadowTLSFailure *failure);
ssize_t OGShadowTLSRead(OGShadowTLS *shadow, uint8_t *bytes, size_t capacity);
int OGShadowTLSWrite(OGShadowTLS *shadow, const uint8_t *bytes, size_t length);
int OGShadowTLSPending(const OGShadowTLS *shadow);
int OGShadowTLSDetach(OGShadowTLS *shadow);
void OGShadowTLSClose(OGShadowTLS *shadow);

#ifdef __cplusplus
}
#endif

#endif
