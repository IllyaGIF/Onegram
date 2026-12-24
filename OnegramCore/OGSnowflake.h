#ifndef OG_SNOWFLAKE_H
#define OG_SNOWFLAKE_H

#include "OGCoreTLS.h"
#include <stdint.h>

typedef struct {
    const char *broker;
    const char *fronts;
    const char *ice;
    const char *fingerprint;
    const char *ampCache;
    const char *sqsQueue;
    const char *sqsCredentials;
    const OGCoreTLSTrust *trust;
    int (*cancelled)(void *);
    void *context;
} OGSnowflakeTarget;

int OGSnowflakeRelay(int local, const OGSnowflakeTarget *target);
int OGSnowflakeProbe(const OGSnowflakeTarget *target);

#endif
