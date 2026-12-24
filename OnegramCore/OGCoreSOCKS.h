#ifndef OG_CORE_SOCKS_H
#define OG_CORE_SOCKS_H
#include <stdint.h>
#include <sys/types.h>

enum {
    OGCoreSOCKSCommandConnect = 1,
    OGCoreSOCKSCommandUDPAssociate = 3
};

enum {
    OGCoreSOCKSReplyGeneralFailure = 1,
    OGCoreSOCKSReplyCommandNotSupported = 7
};

typedef struct {
    char host[256];
    uint16_t port;
    uint8_t command;
} OGCoreSOCKSRequest;

typedef struct {
    void *context;
    ssize_t (*read)(void *context, void *bytes, size_t size);
    ssize_t (*write)(void *context, const void *bytes, size_t size);
} OGCoreSOCKSIO;

int OGCoreReadSOCKSRequest(int fd, OGCoreSOCKSRequest *request);
int OGCoreReadSOCKSRequestAfterVersion(int fd, uint8_t version, OGCoreSOCKSRequest *request);
int OGCoreReadSOCKSRequestWithIO(const OGCoreSOCKSIO *io, OGCoreSOCKSRequest *request);
void OGCoreRejectSOCKSRequest(int fd, uint8_t code);
int OGCoreSendSOCKSReply(int fd, uint8_t code, uint16_t port);
int OGCoreOpenSOCKSDatagramSocket(uint16_t *port);
size_t OGCoreParseSOCKSDatagram(const uint8_t *bytes, size_t length, OGCoreSOCKSRequest *destination);
size_t OGCoreWriteSOCKSDatagramHeader(uint8_t *out, size_t capacity, const char *host, uint16_t port);
#endif
