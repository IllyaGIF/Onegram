#ifndef OG_CORE_PROXY_CODEC_H
#define OG_CORE_PROXY_CODEC_H

#include "OGCoreStream.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    OGProxyProtocolTrojan = 1,
    OGProxyProtocolShadowsocks,
    OGProxyProtocolVMess
} OGProxyProtocol;

typedef enum {
    OGShadowsocksAES128GCM = 1,
    OGShadowsocksAES256GCM,
    OGShadowsocksChaCha20Poly1305,
    OGShadowsocksXChaCha20Poly1305,
    OGShadowsocks2022AES128GCM,
    OGShadowsocks2022AES256GCM,
    OGShadowsocks2022ChaCha20Poly1305
} OGShadowsocksMethod;

typedef enum {
    OGVMessSecurityAES128GCM = 3,
    OGVMessSecurityChaCha20Poly1305 = 4,
    OGVMessSecurityNone = 5,
    OGVMessSecurityZero = 6
} OGVMessSecurity;

typedef struct {
    OGProxyProtocol protocol;
    char password[512];
    OGShadowsocksMethod method;
    uint8_t uuid[16];
    OGVMessSecurity vmessSecurity;
} OGProxyCodecOptions;

typedef struct {
    uint8_t *data;
    size_t length;
    size_t capacity;
} OGProxyBuffer;

typedef struct OGProxyCodec OGProxyCodec;
typedef struct OGShadowsocksPacketSession OGShadowsocksPacketSession;

int OGProxyBufferAppend(OGProxyBuffer *buffer, const uint8_t *bytes, size_t length);
void OGProxyBufferConsume(OGProxyBuffer *buffer, size_t length);
void OGProxyBufferFree(OGProxyBuffer *buffer);

int OGShadowsocksMethodFromName(const char *name, OGShadowsocksMethod *method);
OGProxyCodec *OGProxyCodecCreate(const OGProxyCodecOptions *options, int datagram, const char *host, uint16_t port);
int OGProxyCodecEncode(OGProxyCodec *codec, const uint8_t *bytes, size_t length, OGProxyBuffer *out);
int OGProxyCodecDecode(OGProxyCodec *codec, const uint8_t *bytes, size_t length, OGProxyBuffer *out);
int OGProxyCodecEnded(const OGProxyCodec *codec);
void OGProxyCodecDestroy(OGProxyCodec *codec);

int OGShadowsocksValidateOptions(const OGProxyCodecOptions *options);
OGShadowsocksPacketSession *OGShadowsocksPacketSessionCreate(const OGProxyCodecOptions *options);
int OGShadowsocksPacketSeal(OGShadowsocksPacketSession *session, const char *host, uint16_t port, const uint8_t *payload, size_t length, OGProxyBuffer *out);
int OGShadowsocksPacketOpen(OGShadowsocksPacketSession *session, const uint8_t *packet, size_t length, OGProxyBuffer *payload);
void OGShadowsocksPacketSessionDestroy(OGShadowsocksPacketSession *session);

int OGProxySOCKSConnect(const OGCoreStream *stream, const char *username, const char *password, int udp, const char *host, uint16_t port, char *boundHost, size_t boundHostCapacity, uint16_t *boundPort);
int OGProxyHTTPConnect(const OGCoreStream *stream, const char *username, const char *password, const char *host, uint16_t port);
size_t OGProxyWriteAddress(uint8_t *out, size_t capacity, const char *host, uint16_t port, int portFirst, uint8_t ipv4Type, uint8_t domainType, uint8_t ipv6Type);

#ifdef __cplusplus
}
#endif

#endif
