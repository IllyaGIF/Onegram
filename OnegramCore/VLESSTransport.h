#ifndef VLESS_TRANSPORT_H
#define VLESS_TRANSPORT_H

#include "OGCoreStream.h"
#include "VLESSMux.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    VLTransportKindGRPC = 1,
    VLTransportKindXHTTP = 2
} VLTransportKind;

typedef enum {
    VLXHTTPModePacketUp = 0,
    VLXHTTPModeStreamUp = 1,
    VLXHTTPModeStreamOne = 2
} VLXHTTPMode;

typedef enum {
    VLPlacementPath = 0,
    VLPlacementQuery,
    VLPlacementHeader,
    VLPlacementCookie,
    VLPlacementQueryInHeader,
    VLPlacementBody
} VLPlacement;

typedef struct {
    int32_t from;
    int32_t to;
} VLRange;

enum {
    VLTransportHeaderLimit = 16
};

typedef struct {
    VLTransportKind kind;
    int secure;
    int http11;
    char authority[256];
    char path[1024];
    char query[1024];
    char userAgent[512];
    char headerNames[VLTransportHeaderLimit][64];
    char headerValues[VLTransportHeaderLimit][512];
    int headerCount;
    char grpcPath[1024];
    VLXHTTPMode mode;
    VLRange padding;
    int paddingObfs;
    VLPlacement paddingPlacement;
    char paddingKey[64];
    char paddingHeader[64];
    int paddingTokenish;
    int noGRPCHeader;
    VLRange maxEachPost;
    char uplinkMethod[16];
    VLPlacement sessionPlacement;
    char sessionKey[64];
    char sessionTable[128];
    VLRange sessionLength;
    VLPlacement seqPlacement;
    char seqKey[64];
    VLPlacement dataPlacement;
    char dataKey[64];
    VLRange dataChunk;
    VLRange minPostsInterval;
    int keepAlive;
    int pingTimeout;
    uint32_t streamWindow;
    VLMuxLimits mux;
} VLTransportOptions;

typedef int (*VLTransportOpener)(void *context, OGCoreStream *stream);
typedef int (*VLTransportDialer)(void *context, int download, OGCoreStream *stream);

typedef struct VLHTTPTransport VLHTTPTransport;

void VLTransportDefaultOptions(VLTransportOptions *options, VLTransportKind kind);
int VLTransportGRPCPath(const char *serviceName, int multi, char *out, size_t capacity);
VLHTTPTransport *VLTransportCreate(const VLTransportOptions *options, const OGCoreStream *primary, VLTransportOpener opener, void *openerContext);
VLHTTPTransport *VLTransportCreateSplit(const VLTransportOptions *uploadOptions, const VLTransportOptions *downloadOptions,
                                        const OGCoreStream *download, const OGCoreStream *upload, VLTransportOpener opener, void *openerContext);
VLHTTPTransport *VLTransportCreatePooled(const VLTransportOptions *uploadOptions, const VLTransportOptions *downloadOptions,
                                         VLMuxPool *uploadPool, VLMuxPool *downloadPool,
                                         VLTransportDialer dialer, void *dialerContext, int *classic);
int VLTransportDescriptor(VLHTTPTransport *transport);
int VLTransportWrite(VLHTTPTransport *transport, const uint8_t *bytes, size_t length);
ssize_t VLTransportRead(VLHTTPTransport *transport, uint8_t *bytes, size_t capacity);
int VLTransportPending(VLHTTPTransport *transport);
int VLTransportTimerMillis(VLHTTPTransport *transport);
int VLTransportTick(VLHTTPTransport *transport);
void VLTransportStartRelay(VLHTTPTransport *transport);
const char *VLTransportUserAgent(const char *browser);
void VLTransportDestroy(VLHTTPTransport *transport);

#ifdef __cplusplus
}
#endif

#endif
