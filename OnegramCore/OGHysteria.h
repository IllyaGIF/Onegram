#ifndef OG_HYSTERIA_H
#define OG_HYSTERIA_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    char host[256];
    uint16_t port;
    char serverName[256];
    char auth[512];
    int insecure;
    int hasPin;
    uint8_t pin[32];
    int hasRememberedCertificate;
    uint8_t rememberedCertificate[32];
    char obfsPassword[256];
    int fragmentsHandshake;
    uint16_t fragmentMinimum;
    uint16_t fragmentMaximum;
    uint16_t hopPorts[16][2];
    size_t hopPortCount;
    uint32_t hopInterval;
    uint64_t uploadRate;
    uint64_t downloadRate;
    const char *trustedCertificates;
} OGHysteriaOptions;

typedef struct {
    int observed;
    int changed;
    uint8_t certificate[32];
} OGHysteriaCertificate;

typedef struct OGHysteriaClient OGHysteriaClient;
typedef struct OGHysteriaBridge OGHysteriaBridge;
typedef struct OGHysteriaUDPSession OGHysteriaUDPSession;

OGHysteriaClient *OGHysteriaClientCreate(const OGHysteriaOptions *options, OGHysteriaCertificate *certificate, char *error, size_t errorCapacity);
void OGHysteriaClientRetain(OGHysteriaClient *client);
void OGHysteriaClientRelease(OGHysteriaClient *client);
void OGHysteriaClientClose(OGHysteriaClient *client);
int OGHysteriaClientAlive(OGHysteriaClient *client);

OGHysteriaBridge *OGHysteriaTCPStart(OGHysteriaClient *client, int fd, const char *host, uint16_t port, const uint8_t *initial, size_t initialLength);
void OGHysteriaTCPCancel(OGHysteriaBridge *bridge);
int OGHysteriaTCPWait(OGHysteriaBridge *bridge);

OGHysteriaUDPSession *OGHysteriaUDPOpen(OGHysteriaClient *client);
int OGHysteriaUDPDescriptor(OGHysteriaUDPSession *session);
int OGHysteriaUDPSend(OGHysteriaUDPSession *session, const char *host, uint16_t port, const uint8_t *payload, size_t length);
void OGHysteriaUDPClose(OGHysteriaUDPSession *session);

#ifdef __cplusplus
}
#endif

#endif
