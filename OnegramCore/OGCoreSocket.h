#ifndef OG_CORE_SOCKET_H
#define OG_CORE_SOCKET_H

#include <sys/types.h>
#include <sys/socket.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    OGCoreConnectOK = 0,
    OGCoreConnectNoAddress,
    OGCoreConnectResolveFailed,
    OGCoreConnectRefused,
    OGCoreConnectUnreachable,
    OGCoreConnectTimedOut,
    OGCoreConnectFailed,
    OGCoreConnectResolveTimedOut
} OGCoreConnectFailure;

enum {
    OGCoreSocketAddressLimit = 16
};

typedef struct {
    struct sockaddr_storage storage;
    socklen_t length;
} OGCoreSocketAddress;

int OGCoreSocketPrepare(int fd);
int OGCoreSocketHasNetwork(void);
int OGCoreSocketResolve(const char *host, unsigned short port, double timeout, OGCoreSocketAddress *addresses, int capacity, OGCoreConnectFailure *failure);
int OGCoreSocketPreferredFamily(const char *host);
void OGCoreSocketRememberFamily(const char *host, int family);
void OGCoreSocketOrderAddresses(OGCoreSocketAddress *addresses, int count, int firstFamily);
int OGCoreSocketConnectCancellable(const char *host, unsigned short port, double timeout, OGCoreConnectFailure *failure, int *elapsedMillis, int (*cancelled)(void *), void *context);
int OGCoreSocketConnect(const char *host, unsigned short port, double timeout, OGCoreConnectFailure *failure, int *elapsedMillis);
int OGCoreSocketEcho(const char *host, double timeout);
int OGCoreSocketDuplicate(int fd);
ssize_t OGCoreSocketSend(int fd, const void *bytes, size_t size);
unsigned long OGCoreSocketNetworkGeneration(void);
const char *OGCoreSocketRevision(void);

#ifdef __cplusplus
}
#endif

#endif
