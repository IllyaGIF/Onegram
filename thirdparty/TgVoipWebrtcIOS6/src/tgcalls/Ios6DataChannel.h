#ifndef TGCALLS_IOS6_DATA_CHANNEL_H
#define TGCALLS_IOS6_DATA_CHANNEL_H

#include <stddef.h>
#include <sys/socket.h>
#include <netinet/in.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct TGIOS6DataChannel TGIOS6DataChannel;

TGIOS6DataChannel *TGIOS6DataChannelCreate(const struct sockaddr_storage *stunServers, size_t stunServerCount, int gatherMilliseconds,
                                           int (*cancelled)(void *), void *context);
const char *TGIOS6DataChannelOffer(const TGIOS6DataChannel *channel);
int TGIOS6DataChannelConnect(TGIOS6DataChannel *channel, const char *answer, int timeoutMilliseconds);
void TGIOS6DataChannelDestroy(TGIOS6DataChannel *channel);

#ifdef __cplusplus
}
#endif

#endif
