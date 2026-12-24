#ifndef OG_MASQUE_H
#define OG_MASQUE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

struct evp_pkey_st;

typedef enum {
    OGMASQUETransportHTTP3 = 0,
    OGMASQUETransportHTTP2
} OGMASQUETransport;

typedef enum {
    OGMASQUEFailureNone = 0,
    OGMASQUEFailureNetwork,
    OGMASQUEFailureHandshake,
    OGMASQUEFailureRejected,
    OGMASQUEFailureProtocol
} OGMASQUEFailure;

typedef void (*OGMASQUEPacketHandler)(void *context, const uint8_t *packet, size_t length);

typedef struct {
    OGMASQUETransport transport;
    const char *host;
    uint16_t port;
    const char *serverName;
    const char *authority;
    struct evp_pkey_st *clientKey;
    const uint8_t *clientCertificate;
    size_t clientCertificateLength;
    const uint8_t *peerPublicKey;
    size_t peerPublicKeyLength;
    OGMASQUEPacketHandler handler;
    void *context;
    int (*cancelled)(void *);
    unsigned int connectSeconds;
} OGMASQUEOptions;

typedef struct OGMASQUEClient OGMASQUEClient;

OGMASQUEClient *OGMASQUEClientCreate(const OGMASQUEOptions *options, OGMASQUEFailure *failure, char *error, size_t errorCapacity);
int OGMASQUEClientSend(OGMASQUEClient *client, const uint8_t *packet, size_t length);
size_t OGMASQUEClientPacketLimit(OGMASQUEClient *client);
int OGMASQUEClientAlive(OGMASQUEClient *client);
OGMASQUEFailure OGMASQUEClientFailure(OGMASQUEClient *client, char *error, size_t errorCapacity);
void OGMASQUEClientClose(OGMASQUEClient *client);

#ifdef __cplusplus
}
#endif

#endif
