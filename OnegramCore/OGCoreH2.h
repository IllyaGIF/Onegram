#ifndef OG_CORE_H2_H
#define OG_CORE_H2_H

#include "OGCoreStream.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct OGCoreH2Connection OGCoreH2Connection;

typedef struct {
    const char *name;
    const char *value;
} OGCoreH2Header;

typedef enum {
    OGCoreH2EventUpdated = 0,
    OGCoreH2EventCompleted,
    OGCoreH2EventRejected
} OGCoreH2Event;

typedef void (*OGCoreH2Observer)(void *context, int32_t streamID, OGCoreH2Event event);

OGCoreH2Connection *OGCoreH2Create(const OGCoreStream *stream, int ownsStream);
OGCoreH2Connection *OGCoreH2CreateWithWindow(const OGCoreStream *stream, int ownsStream, uint32_t streamWindow);
void OGCoreH2Destroy(OGCoreH2Connection *connection);
int32_t OGCoreH2Request(OGCoreH2Connection *connection, const OGCoreH2Header *headers, size_t count, int endStream, int discardResponse);
int OGCoreH2Send(OGCoreH2Connection *connection, int32_t streamID, const uint8_t *bytes, size_t length, int endStream);
int OGCoreH2Pump(OGCoreH2Connection *connection);
ssize_t OGCoreH2Receive(OGCoreH2Connection *connection, int32_t streamID, uint8_t *bytes, size_t capacity);
int OGCoreH2Status(OGCoreH2Connection *connection, int32_t streamID);
int OGCoreH2GRPCStatus(OGCoreH2Connection *connection, int32_t streamID);
int OGCoreH2Buffered(OGCoreH2Connection *connection, int32_t streamID);
void OGCoreH2Close(OGCoreH2Connection *connection, int32_t streamID);
int OGCoreH2Pending(OGCoreH2Connection *connection);
int OGCoreH2Descriptor(OGCoreH2Connection *connection);
int OGCoreH2SendPing(OGCoreH2Connection *connection);
uint64_t OGCoreH2IdleMillis(OGCoreH2Connection *connection);
int64_t OGCoreH2PingAgeMillis(OGCoreH2Connection *connection);
int OGCoreH2Failed(OGCoreH2Connection *connection);
void OGCoreH2Observe(OGCoreH2Connection *connection, OGCoreH2Observer observer, void *context);
int OGCoreH2Feed(OGCoreH2Connection *connection, const uint8_t *bytes, size_t length);
int64_t OGCoreH2SendWindow(OGCoreH2Connection *connection, int32_t streamID);
int OGCoreH2CanOpen(OGCoreH2Connection *connection);
size_t OGCoreH2ActiveCount(OGCoreH2Connection *connection);

#ifdef __cplusplus
}
#endif

#endif
