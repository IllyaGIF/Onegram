#ifndef OG_CONNECT_RACE_H
#define OG_CONNECT_RACE_H

#include "OGCoreSocket.h"

#include <stddef.h>

enum {
    OGConnectRaceNoAnswer = -1
};

typedef struct {
    OGCoreSocketAddress address;
    int milliseconds;
} OGConnectRaceEntry;

void OGConnectRace(OGConnectRaceEntry *entries, size_t count, int timeoutMilliseconds, int (*cancelled)(void *context), void *context);

#endif
