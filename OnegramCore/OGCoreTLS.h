#ifndef OG_CORE_TLS_H
#define OG_CORE_TLS_H

#include "OGCoreTLSHello.h"
#include <sys/types.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    OGCoreTLSStatusOK = 0,
    OGCoreTLSStatusIO,
    OGCoreTLSStatusTimeout,
    OGCoreTLSStatusProtocol,
    OGCoreTLSStatusAlert,
    OGCoreTLSStatusCertificate,
    OGCoreTLSStatusIdentity,
    OGCoreTLSStatusMemory
} OGCoreTLSStatus;

typedef struct OGCoreTLS OGCoreTLS;
typedef struct OGCoreTLSTrust OGCoreTLSTrust;

struct evp_pkey_st;

typedef struct {
    const char *serverName;
    const char *const *names;
    size_t nameCount;
    OGCoreTLSProfile profile;
    int insecure;
    const OGCoreTLSTrust *trust;
    int timeoutSeconds;
    const uint8_t *realityKey;
    const uint8_t *realityShortID;
    const uint8_t *realityVersion;
    struct evp_pkey_st *clientKey;
    const uint8_t *clientCertificate;
    size_t clientCertificateLength;
    const uint8_t *peerPublicKey;
    size_t peerPublicKeyLength;
    int (*cancelled)(void *);
    void *cancelContext;
    const char *certificateName;
    int (*signHello)(void *context, uint8_t *hello, size_t length, size_t sessionOffset);
    size_t (*openRecord)(void *context, uint8_t *record, size_t length);
    void *recordContext;
} OGCoreTLSOptions;

typedef struct {
    OGCoreTLSStatus status;
    int alert;
    long verification;
    int verified;
    int certificateKnown;
    uint8_t certificate[32];
    uint16_t version;
    uint16_t cipher;
    char name[256];
} OGCoreTLSReport;

OGCoreTLSTrust *OGCoreTLSTrustCreate(const char *const *bundles, size_t count);
void OGCoreTLSTrustDestroy(OGCoreTLSTrust *trust);

OGCoreTLS *OGCoreTLSConnect(int fd, const OGCoreTLSOptions *options, OGCoreTLSReport *report);
ssize_t OGCoreTLSRead(OGCoreTLS *tls, uint8_t *bytes, size_t capacity);
void OGCoreTLSDetach(OGCoreTLS *tls);
ssize_t OGCoreTLSReadDetached(OGCoreTLS *tls, uint8_t *bytes, size_t capacity);
int OGCoreTLSWrite(OGCoreTLS *tls, const uint8_t *bytes, size_t length);
int OGCoreTLSPending(const OGCoreTLS *tls);
int OGCoreTLSPeerAlert(const OGCoreTLS *tls);
void OGCoreTLSClose(OGCoreTLS *tls);
ssize_t OGCoreTLSAbandon(OGCoreTLS *tls, uint8_t *bytes, size_t capacity);
const char *OGCoreTLSVersionName(uint16_t version);
const char *OGCoreTLSCipherName(uint16_t cipher);

#ifdef __cplusplus
}
#endif

#endif
