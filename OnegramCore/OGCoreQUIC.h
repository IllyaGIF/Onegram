#ifndef OG_CORE_QUIC_H
#define OG_CORE_QUIC_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
    OGQUICStateHandshaking = 0,
    OGQUICStateEstablished,
    OGQUICStateClosed
};

enum {
    OGQUICDatagramLimit = 1200
};

struct evp_pkey_st;

typedef struct {
    const char *serverName;
    const char *alpn;
    int insecure;
    const uint8_t *pinnedCertificateHash;
    const uint8_t *rememberedCertificateHash;
    const char *trustedCertificates;
    uint64_t idleTimeout;
    uint64_t keepAliveInterval;
    int enableDatagrams;
    struct evp_pkey_st *clientKey;
    const uint8_t *clientCertificate;
    size_t clientCertificateLength;
    const uint8_t *peerPublicKey;
    size_t peerPublicKeyLength;
    int offerSecp256r1;
    size_t connectionIDLength;
    int omitServerName;
    uint64_t peerStreamLimit;
} OGQUICOptions;

typedef struct OGQUICConnection OGQUICConnection;

OGQUICConnection *OGQUICConnectionCreate(const OGQUICOptions *options, uint64_t now);
void OGQUICConnectionDestroy(OGQUICConnection *connection);
int OGQUICConnectionReceive(OGQUICConnection *connection, const uint8_t *datagram, size_t length, uint64_t now);
size_t OGQUICConnectionSend(OGQUICConnection *connection, uint8_t *out, size_t capacity, uint64_t now);
uint64_t OGQUICConnectionTimeout(const OGQUICConnection *connection);
void OGQUICConnectionHandleTimeout(OGQUICConnection *connection, uint64_t now);
void OGQUICConnectionSetBandwidth(OGQUICConnection *connection, uint64_t fixedRate, uint64_t rateLimit);
int OGQUICConnectionState(const OGQUICConnection *connection);
const char *OGQUICConnectionError(const OGQUICConnection *connection);
int OGQUICConnectionPeerCloseError(const OGQUICConnection *connection, uint64_t *error);
int OGQUICConnectionPeerCertificateHash(const OGQUICConnection *connection, uint8_t out[32]);
int OGQUICConnectionCertificateChanged(const OGQUICConnection *connection);
int OGQUICConnectionExportKeyingMaterial(const OGQUICConnection *connection, const uint8_t *label, size_t labelLength,
                                         const uint8_t *context, size_t contextLength, uint8_t *out, size_t length);
void OGQUICConnectionClose(OGQUICConnection *connection, uint64_t error, const char *reason);

int64_t OGQUICStreamOpen(OGQUICConnection *connection, int bidirectional);
int64_t OGQUICStreamAccept(OGQUICConnection *connection);
size_t OGQUICStreamWrite(OGQUICConnection *connection, int64_t stream, const uint8_t *bytes, size_t length, int fin);
size_t OGQUICStreamWritable(OGQUICConnection *connection, int64_t stream);
size_t OGQUICStreamRead(OGQUICConnection *connection, int64_t stream, uint8_t *bytes, size_t capacity, int *finished);
void OGQUICStreamReset(OGQUICConnection *connection, int64_t stream, uint64_t error);
int OGQUICStreamExists(OGQUICConnection *connection, int64_t stream);

int OGQUICDatagramSend(OGQUICConnection *connection, const uint8_t *bytes, size_t length);
size_t OGQUICDatagramReceive(OGQUICConnection *connection, uint8_t *bytes, size_t capacity);
size_t OGQUICDatagramMaximum(const OGQUICConnection *connection);
size_t OGQUICDatagramRoom(const OGQUICConnection *connection);
size_t OGQUICDatagramsQueued(const OGQUICConnection *connection);

#ifdef __cplusplus
}
#endif

#endif
