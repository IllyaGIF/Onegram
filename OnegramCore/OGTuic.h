#ifndef OG_TUIC_H
#define OG_TUIC_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    char host[256];
    uint16_t port;
    char serverName[256];
    uint8_t uuid[16];
    char password[512];
    char protocols[256];
    int insecure;
    int hideServerName;
    int streamDatagrams;
    int hasPin;
    uint8_t pin[32];
    int hasRememberedCertificate;
    uint8_t rememberedCertificate[32];
    const char *trustedCertificates;
} OGTuicOptions;

typedef struct {
    int observed;
    int changed;
    uint8_t certificate[32];
} OGTuicCertificate;

typedef struct OGTuicClient OGTuicClient;
typedef struct OGTuicBridge OGTuicBridge;
typedef struct OGTuicUDPSession OGTuicUDPSession;

OGTuicClient *OGTuicClientCreate(const OGTuicOptions *options, OGTuicCertificate *certificate, char *error, size_t errorCapacity);
void OGTuicClientRetain(OGTuicClient *client);
void OGTuicClientRelease(OGTuicClient *client);
void OGTuicClientClose(OGTuicClient *client);
int OGTuicClientAlive(OGTuicClient *client);
int OGTuicClientFailure(OGTuicClient *client, char *out, size_t capacity);

OGTuicBridge *OGTuicTCPStart(OGTuicClient *client, int fd, const char *host, uint16_t port, const uint8_t *initial, size_t initialLength);
void OGTuicTCPCancel(OGTuicBridge *bridge);
int OGTuicTCPWait(OGTuicBridge *bridge);

OGTuicUDPSession *OGTuicUDPOpen(OGTuicClient *client);
int OGTuicUDPDescriptor(OGTuicUDPSession *session);
int OGTuicUDPSend(OGTuicUDPSession *session, const char *host, uint16_t port, const uint8_t *payload, size_t length);
void OGTuicUDPClose(OGTuicUDPSession *session);

#ifdef __cplusplus
}
#endif

#endif
