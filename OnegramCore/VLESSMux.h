#ifndef VLESS_MUX_H
#define VLESS_MUX_H

#include "OGCoreH2.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    int32_t from;
    int32_t to;
} VLMuxSpan;

typedef struct {
    VLMuxSpan concurrency;
    VLMuxSpan connections;
    VLMuxSpan reuseTimes;
    VLMuxSpan requestTimes;
    VLMuxSpan reusableSeconds;
    int keepAlive;
    int pingTimeout;
    int idlePing;
    uint32_t streamWindow;
} VLMuxLimits;

typedef struct VLMuxPool VLMuxPool;
typedef struct VLMuxClient VLMuxClient;
typedef struct VLMuxStream VLMuxStream;

void VLMuxDefaultLimits(VLMuxLimits *limits);
VLMuxPool *VLMuxPoolShared(const char *identity, const VLMuxLimits *limits);
void VLMuxPoolRelease(VLMuxPool *pool);
int VLMuxPoolClassic(VLMuxPool *pool);
void VLMuxPoolSetClassic(VLMuxPool *pool);
VLMuxClient *VLMuxPoolAcquire(VLMuxPool *pool, int *dial);
int VLMuxClientAttach(VLMuxClient *client, const OGCoreStream *stream);
void VLMuxClientAbandon(VLMuxClient *client);
int VLMuxClientAwait(VLMuxClient *client);
int VLMuxClientSpend(VLMuxClient *client);
void VLMuxClientRelease(VLMuxClient *client);

VLMuxStream *VLMuxOpen(VLMuxClient *client, VLMuxStream *leader, const OGCoreH2Header *headers, size_t count, int endStream);
int VLMuxPost(VLMuxClient *client, VLMuxStream *leader, const OGCoreH2Header *headers, size_t count, const uint8_t *body, size_t length);
int VLMuxSend(VLMuxStream *stream, const uint8_t *bytes, size_t length, int endStream);
ssize_t VLMuxReceive(VLMuxStream *stream, uint8_t *bytes, size_t capacity);
int VLMuxStatus(VLMuxStream *stream);
int VLMuxGRPCStatus(VLMuxStream *stream);
int VLMuxDescriptor(VLMuxStream *stream);
void VLMuxStartRelay(VLMuxStream *stream);
void VLMuxClose(VLMuxStream *stream);

#ifdef __cplusplus
}
#endif

#endif
