#ifndef OG_ANYTLS_H
#define OG_ANYTLS_H

#include "OGCoreTLS.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    OGAnyTLSFailureNone = 0,
    OGAnyTLSFailureClosed,
    OGAnyTLSFailureProtocol,
    OGAnyTLSFailureAlert,
    OGAnyTLSFailureRefused,
    OGAnyTLSFailureSilent,
    OGAnyTLSFailureMemory
} OGAnyTLSFailure;

typedef struct OGAnyTLSClient OGAnyTLSClient;
typedef struct OGAnyTLSStream OGAnyTLSStream;

OGAnyTLSClient *OGAnyTLSClientShared(const char *identity, const char *password);
void OGAnyTLSClientRelease(OGAnyTLSClient *client);
OGAnyTLSStream *OGAnyTLSClientReuse(OGAnyTLSClient *client);
OGAnyTLSStream *OGAnyTLSClientAttach(OGAnyTLSClient *client, int fd, OGCoreTLS *tls, int pooled);

int OGAnyTLSDescriptor(const OGAnyTLSStream *stream);
int OGAnyTLSOpen(OGAnyTLSStream *stream, int datagram, const char *host, uint16_t port, const uint8_t *payload, size_t length);
ssize_t OGAnyTLSRead(OGAnyTLSStream *stream, uint8_t *bytes, size_t capacity);
int OGAnyTLSWrite(OGAnyTLSStream *stream, const uint8_t *bytes, size_t length);
int OGAnyTLSPending(const OGAnyTLSStream *stream);
int OGAnyTLSTimerMillis(const OGAnyTLSStream *stream);
int OGAnyTLSTick(OGAnyTLSStream *stream);
int OGAnyTLSStale(const OGAnyTLSStream *stream);
OGAnyTLSFailure OGAnyTLSStreamFailure(const OGAnyTLSStream *stream);
const char *OGAnyTLSMessage(const OGAnyTLSStream *stream);
void OGAnyTLSClose(OGAnyTLSStream *stream);

size_t OGDatagramStreamRequest(uint8_t *out, size_t capacity, const char *host, uint16_t port);
extern const char OGDatagramStreamHost[];
enum {
    OGDatagramStreamPort = 443,
    OGDatagramStreamRequestLimit = 300
};

#ifdef __cplusplus
}
#endif

#endif
