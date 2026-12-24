#ifndef OG_MEEK_H
#define OG_MEEK_H

#include "OGCoreTLS.h"
#include <stdint.h>

typedef struct {
    const char *host;
    const char *path;
    const char *front;
    uint16_t port;
    const OGCoreTLSTrust *trust;
    int (*cancelled)(void *);
    void *context;
} OGMeekTarget;

typedef struct OGMeekClient OGMeekClient;

int OGMeekRelay(int local, const OGMeekTarget *target);
int OGMeekProbe(const OGMeekTarget *target);
OGMeekClient *OGMeekClientCreate(const OGMeekTarget *target);
int OGMeekClientPost(OGMeekClient *client, const char *headers, const uint8_t *body, size_t length,
                     uint8_t *response, size_t capacity, size_t *responseLength);
int OGMeekClientRequest(OGMeekClient *client, const char *method, const char *path, const char *headers,
                        const uint8_t *body, size_t length, uint8_t *response, size_t capacity, size_t *responseLength);
void OGMeekClientDestroy(OGMeekClient *client);

#endif
