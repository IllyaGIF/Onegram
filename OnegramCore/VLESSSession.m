#import "VLESSSession.h"
#import "VLESSProtocol.h"
#import "VLESSEncryption.h"
#import "VLESSVision.h"
#import "VLESSEncoding.h"
#import "OGCoreSupport.h"

#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>
#include <openssl/x509_vfy.h>
#import "OGCoreTLS.h"
#import "OGCoreTLSRoots.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTOnegramCoreTLSRoots.h"
#import "OGCoreSocket.h"
#import "OGCoreSOCKS.h"
#import "VLESSTransport.h"
#import "OGCoreProxyCodec.h"
#import "AWGTunnel.h"
#import "AWGConfig.h"
#import "OGHysteria.h"
#import "OGTuic.h"
#import "VLESSCertificateTrust.h"
#import "VLESSChain.h"
#import "OGAnyTLS.h"
#import "OGShadowTLS.h"
#include <openssl/evp.h>
#include <openssl/rand.h>
#include <openssl/sha.h>

@class VLESSSession;

typedef struct {
    int      fd;
    OGCoreTLS *tls;
    VLEncryption *encryption;
    VLEncryptionClient *encryptionClient;
    VLVision vision;
    int      framing;
    uint64_t frameRemaining;
    VLHTTPTransport *transport;
    char     alpn[16];
    OGProxyCodec *codec;
    OGProxyBuffer decoded;
    BOOL     responseless;
    char    *upgradeRequest;
    char     upgradeAccept[32];
    char     earlyHeader[64];
    size_t   earlyLimit;
    int      upgradeState;
    BOOL     upgradeWebSocket;
    int      upgradeStatus;
    int      heartbeat;
    OGShadowTLS *shadow;
    OGAnyTLSStream *any;
    VLESSSession *owner;
} VLLink;

enum {
    VLUpgradeNone = 0,
    VLUpgradeDeferred = 1,
    VLUpgradeAwaitingResponse = 2
};

enum {
    VLFramingStream = 0,
    VLFramingWebSocket = 1
};

enum {
    VLDatagramFlowLimit = 8,
    VLDatagramFlowCapacity = 66048,
    VLDatagramScratchCapacity = 65536 + 512
};

typedef struct {
    VLLink link;
    int socket;
    OGShadowsocksPacketSession *packetSession;
    char host[256];
    uint16_t port;
    BOOL open;
    BOOL cone;
    BOOL headerSent;
    BOOL headerSkipped;
    BOOL fresh;
    NSTimeInterval usedAt;
    NSTimeInterval heartbeatAt;
    uint8_t *buffer;
    size_t buffered;
} VLDatagramFlow;

static const NSTimeInterval VLDatagramFlowIdleLimit = 30.0;

static struct timeval VLTimevalFromInterval(NSTimeInterval interval) {
    struct timeval value = {(time_t)interval, (suseconds_t)((interval - (time_t)interval) * 1e6)};
    return value;
}

static void VLSetReceiveTimeout(int fd, NSTimeInterval interval) {
    struct timeval timeout = VLTimevalFromInterval(interval);
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
}

static ssize_t VLSocketReceive(int fd, uint8_t *bytes, size_t capacity) {
    ssize_t n;
    do n = recv(fd, bytes, capacity, 0); while (n < 0 && errno == EINTR);
    return n;
}

static BOOL VLSocketSendAll(int fd, const uint8_t *bytes, size_t length) {
    size_t sent = 0;
    while (sent < length) {
        ssize_t n = OGCoreSocketSend(fd, bytes + sent, length - sent);
        if (n > 0) sent += (size_t)n;
        else if (n == 0 || errno != EINTR) return NO;
    }
    return YES;
}

static int VLAcceptedDescriptor(int fd, NSTimeInterval timeout) {
    struct timeval sendTimeout = VLTimevalFromInterval(timeout);
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &sendTimeout, sizeof(sendTimeout));
    VLSetReceiveTimeout(fd, timeout);
    return fd;
}

static int VLConnectTCP(NSString *host, uint16_t port, NSTimeInterval timeout, OGCoreConnectFailure *failure) {
    int fd = OGCoreSocketConnect([host UTF8String], port, timeout, failure, NULL);
    return fd < 0 ? -1 : VLAcceptedDescriptor(fd, timeout);
}

typedef struct {
    uint8_t *data;
    size_t start;
    size_t end;
} VLHeldBytes;

static ssize_t VLSocketSendAvailable(int fd, const uint8_t *bytes, size_t length) {
    size_t sent = 0;
    while (sent < length) {
        ssize_t n = OGCoreSocketSend(fd, bytes + sent, length - sent);
        if (n > 0) sent += (size_t)n;
        else if (n < 0 && errno == EINTR) continue;
        else if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == ENOBUFS)) break;
        else return -1;
    }
    return (ssize_t)sent;
}

static BOOL VLHeldBytesSend(VLHeldBytes *held, int fd) {
    ssize_t sent = VLSocketSendAvailable(fd, held->data + held->start, held->end - held->start);
    if (sent < 0) return NO;
    held->start += (size_t)sent;
    if (held->start < held->end) return YES;
    free(held->data);
    memset(held, 0, sizeof(*held));
    return YES;
}

static BOOL VLHeldBytesOffer(VLHeldBytes *held, int fd, const uint8_t *bytes, size_t length) {
    ssize_t sent = VLSocketSendAvailable(fd, bytes, length);
    if (sent < 0) return NO;
    if ((size_t)sent == length) return YES;
    held->data = malloc(length - (size_t)sent);
    if (!held->data) return NO;
    held->start = 0;
    held->end = length - (size_t)sent;
    memcpy(held->data, bytes + sent, held->end);
    return YES;
}

static BOOL VLXHTTPUsesHTTP11(VLESSConfig *config, const char *alpn) {
    BOOL onlyHTTP11 = config.alpn.count == 1 && [[config.alpn objectAtIndex:0] isEqualToString:@"http/1.1"];
    return config.security == VLSecurityNone || (config.security == VLSecurityTLS && (onlyHTTP11 || strcmp(alpn, "h2") != 0));
}

static NSString *VLTLSFailureDescription(const OGCoreTLSReport *report) {
    if (report->status == OGCoreTLSStatusCertificate) {
        switch (report->verification) {
            case X509_V_ERR_CERT_HAS_EXPIRED: return @"TLS: сертификат сервера просрочен";
            case X509_V_ERR_CERT_NOT_YET_VALID: return @"TLS: сертификат ещё не действует, проверьте дату на устройстве";
            case X509_V_ERR_HOSTNAME_MISMATCH:
            case X509_V_ERR_IP_ADDRESS_MISMATCH: return @"TLS: сертификат выдан на другое имя, проверьте SNI";
            case X509_V_ERR_DEPTH_ZERO_SELF_SIGNED_CERT:
            case X509_V_ERR_SELF_SIGNED_CERT_IN_CHAIN: return @"TLS: самоподписанный сертификат";
            case X509_V_ERR_UNABLE_TO_GET_ISSUER_CERT:
            case X509_V_ERR_UNABLE_TO_GET_ISSUER_CERT_LOCALLY:
            case X509_V_ERR_UNABLE_TO_VERIFY_LEAF_SIGNATURE: return @"TLS: сертификат выдан недоверенным центром";
            default: return @"TLS: сертификат не прошёл проверку";
        }
    }
    if (report->status == OGCoreTLSStatusAlert || report->status == OGCoreTLSStatusProtocol) return @"TLS: сервер отклонил рукопожатие";
    if (report->status == OGCoreTLSStatusTimeout) return @"TLS: сервер не ответил";
    if (report->status == OGCoreTLSStatusIO) return @"TLS: сервер разорвал соединение";
    return @"TLS: рукопожатие не удалось";
}

static const OGCoreTLSTrust *VLTrustedRoots(void) {
    static OGCoreTLSTrust *trust;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        const char *bundles[] = {MTOnegramCoreTLSRoots, OGCoreTLSRoots};
        trust = OGCoreTLSTrustCreate(bundles, sizeof(bundles) / sizeof(bundles[0]));
    });
    return trust;
}

static NSString *VLHexString(const uint8_t *bytes, size_t length) {
    NSMutableString *hex = [NSMutableString stringWithCapacity:length * 2];
    for (size_t i = 0; i < length; i++) [hex appendFormat:@"%02x", bytes[i]];
    return hex;
}

static NSString * const VLCertificateChangedFailure = @"Сертификат сервера изменился, возможен перехват трафика. Нажмите на сервер, чтобы решить, доверять ли ему";

#define VLSessionLog(...) do { if (!self->_quiet) OGCoreLog(__VA_ARGS__); } while (0)

@interface VLESSSession ()
- (void)unwatchDescriptor:(int)fd;
- (void)setDepth:(NSUInteger)depth;
@end

static void VLLinkReset(VLLink *link) {
    memset(link, 0, sizeof(*link));
    link->fd = -1;
}

static void VLLinkClose(VLLink *link) {
    if (link->encryption) {
        VLEncryptionClose(link->encryption);
        link->encryption = NULL;
    }
    VLEncryptionClientRelease(link->encryptionClient);
    link->encryptionClient = NULL;
    if (link->codec) {
        OGProxyCodecDestroy(link->codec);
        link->codec = NULL;
    }
    OGProxyBufferFree(&link->decoded);
    if (link->transport) {
        VLTransportDestroy(link->transport);
        link->transport = NULL;
    }
    if (link->any) {
        [link->owner unwatchDescriptor:link->fd];
        OGAnyTLSClose(link->any);
        link->any = NULL;
        link->fd = -1;
    }
    if (link->tls) {
        OGCoreTLSClose(link->tls);
        link->tls = NULL;
    }
    OGShadowTLSClose(link->shadow);
    link->shadow = NULL;
    if (link->fd >= 0) { close(link->fd); link->fd = -1; }
    free(link->upgradeRequest);
    link->upgradeRequest = NULL;
    link->upgradeState = VLUpgradeNone;
}

static BOOL VLLinkWriteRaw(VLLink *link, const uint8_t *bytes, size_t length);
static BOOL VLLinkWriteStream(VLLink *link, const uint8_t *bytes, size_t length);

static size_t VLVisionFrame(VLVision *v, const uint8_t *content, size_t contentLen,
                            uint8_t *out, size_t outCap) {
    size_t padLen = (size_t)(arc4random() & 0xff);
    size_t need = (v->uuidSent ? 0 : 16) + 5 + contentLen + padLen;
    if (need > outCap) {
        if ((v->uuidSent ? 0 : 16) + 5 + contentLen > outCap) return 0;
        padLen = outCap - ((v->uuidSent ? 0 : 16) + 5 + contentLen);
    }
    size_t n = 0;
    if (!v->uuidSent) { memcpy(out, v->uuid, 16); n = 16; v->uuidSent = 1; }
    out[n++] = 1;
    out[n++] = (uint8_t)(contentLen >> 8);
    out[n++] = (uint8_t)contentLen;
    out[n++] = (uint8_t)(padLen >> 8);
    out[n++] = (uint8_t)padLen;
    if (contentLen) { memcpy(out + n, content, contentLen); n += contentLen; }
    for (size_t i = 0; i < padLen; i++) out[n++] = (uint8_t)(arc4random() & 0xff);
    v->padOut = 0;
    return n;
}

static BOOL VLLinkWriteEncoded(VLLink *link, const uint8_t *bytes, size_t length) {
    OGProxyBuffer encoded = {0};
    BOOL written = OGProxyCodecEncode(link->codec, bytes, length, &encoded) && VLLinkWriteRaw(link, encoded.data, encoded.length);
    OGProxyBufferFree(&encoded);
    return written;
}

static BOOL VLLinkWrite(VLLink *link, const uint8_t *bytes, size_t length) {
    if (link->codec) return VLLinkWriteEncoded(link, bytes, length);
    if (link->vision.active && link->vision.padOut) {
        uint8_t frame[20480];
        size_t chunk = length > 16384 ? 16384 : length;
        size_t n = VLVisionFrame(&link->vision, bytes, chunk, frame, sizeof(frame));
        if (!n || !VLLinkWriteRaw(link, frame, n)) return NO;
        if (chunk == length) return YES;
        return VLLinkWriteRaw(link, bytes + chunk, length - chunk);
    }
    return VLLinkWriteRaw(link, bytes, length);
}

static BOOL VLLinkWriteStream(VLLink *link, const uint8_t *bytes, size_t length) {
    if (link->tls) return OGCoreTLSWrite(link->tls, bytes, length) != 0;
    if (link->shadow) return OGShadowTLSWrite(link->shadow, bytes, length) != 0;
    return VLSocketSendAll(link->fd, bytes, length);
}

static ssize_t VLLinkReadRaw(VLLink *link, uint8_t *bytes, size_t capacity);

#define VL_AGAIN (-2)

static BOOL VLLinkHasPending(VLLink *link);

static ssize_t VLLinkReadDecoded(VLLink *link, uint8_t *bytes, size_t capacity) {
    for (;;) {
        if (link->decoded.length) {
            size_t length = link->decoded.length < capacity ? link->decoded.length : capacity;
            memcpy(bytes, link->decoded.data, length);
            OGProxyBufferConsume(&link->decoded, length);
            return (ssize_t)length;
        }
        if (OGProxyCodecEnded(link->codec)) return 0;
        ssize_t n = VLLinkReadRaw(link, bytes, capacity);
        if (n <= 0) return n;
        if (!OGProxyCodecDecode(link->codec, bytes, (size_t)n, &link->decoded)) return -1;
        if (!link->decoded.length && !VLLinkHasPending(link) && !OGProxyCodecEnded(link->codec)) return VL_AGAIN;
    }
}

static ssize_t VLLinkUnpad(VLLink *link, uint8_t *bytes, size_t length) {
    ssize_t kept = VLVisionUnpad(&link->vision, bytes, length);
    if (link->vision.directIn) {
        if (link->encryption) VLEncryptionPassThrough(link->encryption);
        else if (link->tls) OGCoreTLSDetach(link->tls);
    }
    return kept;
}

static ssize_t VLLinkReadDirect(VLLink *link, uint8_t *bytes, size_t capacity) {
    if (link->encryption) return VLEncryptionRead(link->encryption, bytes, capacity);
    if (link->tls) return OGCoreTLSReadDetached(link->tls, bytes, capacity);
    return VLSocketReceive(link->fd, bytes, capacity);
}

static ssize_t VLLinkRead(VLLink *link, uint8_t *bytes, size_t capacity) {
    if (link->codec) return VLLinkReadDecoded(link, bytes, capacity);
    for (;;) {
        if (link->vision.directIn) return VLLinkReadDirect(link, bytes, capacity);
        ssize_t n = VLLinkReadRaw(link, bytes, capacity);
        if (n <= 0 || !link->vision.active ||
            !link->vision.headerDone || link->vision.inDone) return n;
        ssize_t kept = VLLinkUnpad(link, bytes, (size_t)n);
        if (kept) return kept;
    }
}

static ssize_t VLLinkAfterVLESSHeader(VLLink *link, uint8_t *body, size_t length) {
    if (!link->vision.active || link->vision.headerDone) return length;
    link->vision.headerDone = 1;
    if (!length) return 0;
    return VLLinkUnpad(link, body, length);
}

static ssize_t VLLinkReadStream(VLLink *link, uint8_t *bytes, size_t capacity) {
    if (link->tls) return OGCoreTLSRead(link->tls, bytes, capacity);
    if (link->shadow) return OGShadowTLSRead(link->shadow, bytes, capacity);
    return VLSocketReceive(link->fd, bytes, capacity);
}

static int VLLinkReadStreamExactly(VLLink *link, uint8_t *bytes, size_t length) {
    size_t got = 0;
    while (got < length) {
        ssize_t n = VLLinkReadStream(link, bytes + got, length - got);
        if (n == VL_AGAIN) continue;
        if (n <= 0) return n == 0 ? 0 : -1;
        got += (size_t)n;
    }
    return 1;
}

static BOOL VLLinkWriteFrame(VLLink *link, uint8_t opcode, const uint8_t *bytes, size_t length) {
    size_t headerLength = length < 126 ? 6 : length <= 65535 ? 8 : 14;
    uint8_t *frame = malloc(headerLength + length);
    if (!frame) return NO;
    frame[0] = (uint8_t)(0x80 | opcode);
    if (length < 126) {
        frame[1] = (uint8_t)(0x80 | length);
    } else if (length <= 65535) {
        frame[1] = 0x80 | 126;
        frame[2] = (uint8_t)(length >> 8);
        frame[3] = (uint8_t)length;
    } else {
        frame[1] = 0x80 | 127;
        for (int i = 0; i < 8; i++) frame[2 + i] = (uint8_t)((uint64_t)length >> (56 - 8 * i));
    }
    uint8_t *mask = frame + headerLength - 4;
    uint32_t key = arc4random();
    memcpy(mask, &key, 4);
    for (size_t i = 0; i < length; i++) frame[headerLength + i] = bytes[i] ^ mask[i & 3];
    BOOL written = VLLinkWriteStream(link, frame, headerLength + length);
    free(frame);
    return written;
}

static ssize_t VLLinkReadFrame(VLLink *link, uint8_t *bytes, size_t capacity) {
    for (;;) {
        if (link->frameRemaining) {
            size_t wanted = capacity < link->frameRemaining ? capacity : (size_t)link->frameRemaining;
            ssize_t n = VLLinkReadStream(link, bytes, wanted);
            if (n > 0) link->frameRemaining -= (uint64_t)n;
            return n;
        }
        uint8_t header[8];
        int status = VLLinkReadStreamExactly(link, header, 2);
        if (status <= 0) return status;
        uint8_t opcode = header[0] & 0x0f;
        uint64_t length = header[1] & 0x7f;
        if (header[1] & 0x80) return -1;
        if (length == 126) {
            if ((status = VLLinkReadStreamExactly(link, header, 2)) <= 0) return status < 0 ? -1 : 0;
            length = ((uint64_t)header[0] << 8) | header[1];
        } else if (length == 127) {
            if ((status = VLLinkReadStreamExactly(link, header, 8)) <= 0) return status < 0 ? -1 : 0;
            length = 0;
            for (int i = 0; i < 8; i++) length = (length << 8) | header[i];
        }
        if (opcode >= 0x8) {
            uint8_t control[125];
            if (length > sizeof(control)) return -1;
            if (length && (status = VLLinkReadStreamExactly(link, control, (size_t)length)) <= 0) return status < 0 ? -1 : 0;
            if (opcode == 0x8) return 0;
            if (opcode == 0x9 && !VLLinkWriteFrame(link, 0xA, control, (size_t)length)) return -1;
            return VL_AGAIN;
        }
        if (!length) return VL_AGAIN;
        link->frameRemaining = length;
    }
}

static BOOL VLLinkReadUpgradeResponse(VLLink *link) {
    char response[8192];
    size_t length = 0;
    BOOL complete = NO;
    while (!complete && length < sizeof(response) - 1) {
        if (VLLinkReadStreamExactly(link, (uint8_t *)response + length, 1) <= 0) return NO;
        length++;
        complete = length >= 4 && memcmp(response + length - 4, "\r\n\r\n", 4) == 0;
    }
    response[length] = 0;
    if (!complete) {
        link->upgradeStatus = -1;
        return NO;
    }
    link->upgradeStatus = length >= 12 && strncmp(response, "HTTP/1.", 7) == 0 ? atoi(response + 9) : -1;
    if (length < 12 || strncmp(response, "HTTP/1.1 101", 12) != 0) {
        if (![link->owner quiet]) OGCoreLog(@"[vless] сервер не принял %@ (%.*s)", link->upgradeWebSocket ? @"WebSocket" : @"HTTPUpgrade", (int)MIN(length, (size_t)40), response);
        return NO;
    }
    if (link->upgradeWebSocket) {
        BOOL accepted = NO;
        size_t expectedLength = strlen(link->upgradeAccept);
        for (char *line = strstr(response, "\r\n"); line && line[2]; line = strstr(line + 2, "\r\n")) {
            char *name = line + 2;
            if (strncasecmp(name, "Sec-WebSocket-Accept:", 21) != 0) continue;
            char *value = name + 21;
            while (*value == ' ' || *value == '\t') value++;
            accepted = strncmp(value, link->upgradeAccept, expectedLength) == 0 &&
                (value[expectedLength] == '\r' || value[expectedLength] == ' ' || value[expectedLength] == '\t');
            break;
        }
        if (!accepted) {
            link->upgradeStatus = -1;
            return NO;
        }
    }
    link->framing = link->upgradeWebSocket ? VLFramingWebSocket : VLFramingStream;
    link->frameRemaining = 0;
    link->upgradeState = VLUpgradeNone;
    return YES;
}

static BOOL VLLinkSendUpgrade(VLLink *link, const uint8_t *early, size_t earlyLength) {
    if (!link->upgradeRequest) return NO;
    size_t requestLength = strlen(link->upgradeRequest);
    size_t encodedCapacity = earlyLength ? (earlyLength + 2) / 3 * 4 + 1 : 0;
    char *request = malloc(requestLength + strlen(link->earlyHeader) + encodedCapacity + 8);
    if (!request) return NO;
    memcpy(request, link->upgradeRequest, requestLength);
    size_t length = requestLength;
    if (earlyLength) {
        char *encoded = request + requestLength + strlen(link->earlyHeader) + 2;
        int written = EVP_EncodeBlock((unsigned char *)encoded, early, (int)earlyLength);
        while (written > 0 && encoded[written - 1] == '=') written--;
        for (int i = 0; i < written; i++) encoded[i] = encoded[i] == '+' ? '-' : encoded[i] == '/' ? '_' : encoded[i];
        memcpy(request + length, link->earlyHeader, strlen(link->earlyHeader));
        length += strlen(link->earlyHeader);
        request[length++] = ':';
        request[length++] = ' ';
        length += (size_t)written;
        request[length++] = '\r';
        request[length++] = '\n';
    }
    request[length++] = '\r';
    request[length++] = '\n';
    BOOL sent = VLLinkWriteStream(link, (const uint8_t *)request, length);
    free(request);
    free(link->upgradeRequest);
    link->upgradeRequest = NULL;
    return sent;
}

static BOOL VLLinkFinishUpgrade(VLLink *link, const uint8_t *bytes, size_t length, BOOL *consumed) {
    if (consumed) *consumed = NO;
    if (link->upgradeState == VLUpgradeAwaitingResponse) return VLLinkReadUpgradeResponse(link);
    if (link->upgradeState != VLUpgradeDeferred) return YES;
    if (!link->upgradeWebSocket) {
        if (!VLLinkSendUpgrade(link, NULL, 0)) return NO;
        link->upgradeState = VLUpgradeAwaitingResponse;
        link->framing = VLFramingStream;
        return YES;
    }
    BOOL early = bytes && length && length <= link->earlyLimit;
    if (!VLLinkSendUpgrade(link, early ? bytes : NULL, early ? length : 0) || !VLLinkReadUpgradeResponse(link)) return NO;
    if (consumed) *consumed = early;
    return YES;
}

static BOOL VLLinkHeartbeat(VLLink *link) {
    return link->framing != VLFramingWebSocket || link->upgradeState != VLUpgradeNone || VLLinkWriteFrame(link, 0x9, NULL, 0);
}

static int VLLinkTimerMillis(VLLink *link) {
    int timer = link->transport ? VLTransportTimerMillis(link->transport) : -1;
    if (link->any) timer = OGAnyTLSTimerMillis(link->any);
    if (link->heartbeat > 0 && (timer < 0 || link->heartbeat * 1000 < timer)) timer = link->heartbeat * 1000;
    return timer;
}

static BOOL VLLinkTickCarrier(VLLink *link) {
    if (link->any) return OGAnyTLSTick(link->any) != 0;
    return !link->transport || VLTransportTick(link->transport);
}

static BOOL VLLinkTick(VLLink *link) {
    if (link->any && !OGAnyTLSTick(link->any)) return NO;
    if (link->transport && !VLTransportTick(link->transport)) return NO;
    return link->heartbeat <= 0 || VLLinkHeartbeat(link);
}

static BOOL VLDatagramFlowTick(VLDatagramFlow *flow, NSTimeInterval now) {
    VLLink *link = &flow->link;
    if (link->any && !OGAnyTLSTick(link->any)) return NO;
    if (link->transport && VLTransportTimerMillis(link->transport) == 0 && !VLTransportTick(link->transport)) return NO;
    if (link->heartbeat <= 0 || (now >= flow->heartbeatAt && now - flow->heartbeatAt < link->heartbeat)) return YES;
    flow->heartbeatAt = now;
    return VLLinkHeartbeat(link);
}

static BOOL VLLinkWriteCarrier(VLLink *link, const uint8_t *bytes, size_t length) {
    if (link->upgradeState == VLUpgradeDeferred) {
        BOOL consumed = NO;
        if (!VLLinkFinishUpgrade(link, bytes, length, &consumed)) return NO;
        if (consumed) return YES;
    }
    if (link->any) return OGAnyTLSWrite(link->any, bytes, length) != 0;
    if (link->transport) return VLTransportWrite(link->transport, bytes, length) != 0;
    if (link->framing == VLFramingWebSocket) return VLLinkWriteFrame(link, 0x2, bytes, length);
    return VLLinkWriteStream(link, bytes, length);
}

static ssize_t VLLinkReadCarrier(VLLink *link, uint8_t *bytes, size_t capacity) {
    if (link->upgradeState != VLUpgradeNone && !VLLinkFinishUpgrade(link, NULL, 0, NULL)) return -1;
    if (link->any) return OGAnyTLSRead(link->any, bytes, capacity);
    if (link->transport) return VLTransportRead(link->transport, bytes, capacity);
    if (link->framing == VLFramingWebSocket) return VLLinkReadFrame(link, bytes, capacity);
    return VLLinkReadStream(link, bytes, capacity);
}

static BOOL VLLinkWriteRaw(VLLink *link, const uint8_t *bytes, size_t length) {
    if (link->encryption) return VLEncryptionWrite(link->encryption, bytes, length) != 0;
    return VLLinkWriteCarrier(link, bytes, length);
}

static ssize_t VLLinkReadRaw(VLLink *link, uint8_t *bytes, size_t capacity) {
    if (link->encryption) return VLEncryptionRead(link->encryption, bytes, capacity);
    return VLLinkReadCarrier(link, bytes, capacity);
}

static BOOL VLLinkStreamPending(VLLink *link) {
    if (link->any) return OGAnyTLSPending(link->any) != 0;
    if (!link->tls && link->shadow) return OGShadowTLSPending(link->shadow) != 0;
    return link->tls && OGCoreTLSPending(link->tls);
}

static BOOL VLLinkHasPending(VLLink *link) {
    if (link->decoded.length) return YES;
    if (link->encryption && VLEncryptionPending(link->encryption)) return YES;
    if (link->transport) return VLTransportPending(link->transport) != 0;
    return VLLinkStreamPending(link);
}

static BOOL VLLinkStale(VLLink *link) {
    if (link->any) return OGAnyTLSStale(link->any) != 0;
    return link->encryption && VLEncryptionStale(link->encryption);
}

static ssize_t VLCarrierRead(void *context, uint8_t *bytes, size_t capacity) {
    return VLLinkReadCarrier(context, bytes, capacity);
}

static int VLCarrierWrite(void *context, const uint8_t *bytes, size_t length) {
    return VLLinkWriteCarrier(context, bytes, length) ? 1 : 0;
}

static ssize_t VLStreamRead(void *context, uint8_t *bytes, size_t capacity) {
    return VLLinkReadStream(context, bytes, capacity);
}

static int VLStreamWrite(void *context, const uint8_t *bytes, size_t length) {
    return VLLinkWriteStream(context, bytes, length) ? 1 : 0;
}

static int VLStreamPending(void *context) {
    return VLLinkStreamPending(context) ? 1 : 0;
}

static int VLStreamDescriptor(void *context) {
    return ((VLLink *)context)->fd;
}

static void VLStreamCloseOwned(void *context) {
    VLLinkClose(context);
    free(context);
}

static void VLStreamForLink(VLLink *link, OGCoreStream *stream, BOOL owned) {
    stream->context = link;
    stream->read = VLStreamRead;
    stream->write = VLStreamWrite;
    stream->pending = VLStreamPending;
    stream->descriptor = VLStreamDescriptor;
    stream->close = owned ? VLStreamCloseOwned : NULL;
}

@interface VLESSSession ()
- (BOOL)openSecondaryStream:(OGCoreStream *)stream;
- (int)dialSharedStream:(OGCoreStream *)stream download:(BOOL)download;
@end

static int VLOpenSecondaryStream(void *context, OGCoreStream *stream) {
    return [(VLESSSession *)context openSecondaryStream:stream] ? 1 : 0;
}

static int VLDialSharedStream(void *context, int download, OGCoreStream *stream) {
    return [(VLESSSession *)context dialSharedStream:stream download:download != 0];
}

static BOOL VLSharesConnections(VLESSConfig *config) {
    if (config.transport == VLTransportGRPC) return YES;
    if (config.transport != VLTransportXHTTP) return NO;
    if (config.security == VLSecurityReality) return YES;
    return config.security == VLSecurityTLS && !(config.alpn.count == 1 && [[config.alpn objectAtIndex:0] isEqualToString:@"http/1.1"]);
}

static NSString * const VLTelegramProbeHost = @"149.154.167.51";
static const uint16_t VLTelegramProbePort = 443;

enum {
    VLTelegramProbeRequestLength = 48,
    VLTelegramProbeAnswerLength = 44
};

typedef NS_ENUM(NSInteger, VLTelegramAnswer) {
    VLTelegramAnswerIncomplete,
    VLTelegramAnswerValid,
    VLTelegramAnswerInvalid
};

typedef struct {
    uint8_t request[VLTelegramProbeRequestLength];
    uint8_t nonce[16];
} VLTelegramProbe;

static void VLWriteLE32(uint8_t *out, uint32_t value) {
    out[0] = (uint8_t)value;
    out[1] = (uint8_t)(value >> 8);
    out[2] = (uint8_t)(value >> 16);
    out[3] = (uint8_t)(value >> 24);
}

static uint32_t VLReadLE32(const uint8_t *bytes) {
    return (uint32_t)bytes[0] | ((uint32_t)bytes[1] << 8) | ((uint32_t)bytes[2] << 16) | ((uint32_t)bytes[3] << 24);
}

static void VLTelegramProbePrepare(VLTelegramProbe *probe) {
    for (size_t i = 0; i < sizeof(probe->nonce); i++) probe->nonce[i] = (uint8_t)arc4random();
    uint8_t *out = probe->request;
    uint64_t messageId = (uint64_t)time(NULL) << 32;
    VLWriteLE32(out, 0xeeeeeeeeU);
    VLWriteLE32(out + 4, VLTelegramProbeRequestLength - 8);
    memset(out + 8, 0, 8);
    VLWriteLE32(out + 16, (uint32_t)messageId);
    VLWriteLE32(out + 20, (uint32_t)(messageId >> 32));
    VLWriteLE32(out + 24, 20);
    VLWriteLE32(out + 28, 0xbe7e8ef1U);
    memcpy(out + 32, probe->nonce, sizeof(probe->nonce));
}

static VLTelegramAnswer VLTelegramProbeAnswer(const VLTelegramProbe *probe, const uint8_t *bytes, size_t length) {
    static const uint8_t unencrypted[8] = {0};
    if (length < 4) return VLTelegramAnswerIncomplete;
    uint32_t frame = VLReadLE32(bytes);
    if (frame == 4) {
        if (length < 8) return VLTelegramAnswerIncomplete;
        return (int32_t)VLReadLE32(bytes + 4) < 0 ? VLTelegramAnswerValid : VLTelegramAnswerInvalid;
    }
    if (frame < VLTelegramProbeAnswerLength - 4) return VLTelegramAnswerInvalid;
    if (length < VLTelegramProbeAnswerLength) return VLTelegramAnswerIncomplete;
    if (memcmp(bytes + 4, unencrypted, sizeof(unencrypted)) != 0 || VLReadLE32(bytes + 24) != 0x05162463U)
        return VLTelegramAnswerInvalid;
    return memcmp(bytes + 28, probe->nonce, sizeof(probe->nonce)) == 0 ? VLTelegramAnswerValid : VLTelegramAnswerInvalid;
}

static NSString *VLTelegramAnswerFailure(VLTelegramAnswer answer, size_t length) {
    if (answer == VLTelegramAnswerInvalid) return @"Telegram: вместо Telegram ответил другой узел";
    return length ? @"Telegram: ответ оборвался" : @"Telegram не ответил через сервер: выход сервера не пускает к Telegram";
}

enum {
    VLRelayBufferSize = 128 * 1024
};

@interface VLRelay : NSObject {
    VLESSSession *_session;
    NSString *_failure;
    int _waiting;
    BOOL _cancelled;
}
- (instancetype)initWithConfig:(VLESSConfig *)config depth:(NSUInteger)depth;
- (int)openToHost:(NSString *)host port:(uint16_t)port timeout:(NSTimeInterval)timeout;
- (NSString *)failure;
- (void)cancel;
@end

@implementation VLRelay

- (instancetype)initWithConfig:(VLESSConfig *)config depth:(NSUInteger)depth {
    self = [super init];
    if (self) {
        _session = [[VLESSSession alloc] initWithConfig:config];
        [_session setDepth:depth];
        _waiting = -1;
    }
    return self;
}

- (void)dealloc {
    [_session release];
    [_failure release];
    [super dealloc];
}

- (NSString *)failure {
    @synchronized (self) { return [[_failure retain] autorelease]; }
}

- (void)cancel {
    [_session cancel];
    @synchronized (self) {
        _cancelled = YES;
        if (_waiting >= 0) shutdown(_waiting, SHUT_RDWR);
    }
}

- (void)serve:(NSDictionary *)job {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    int fd = [[job objectForKey:@"descriptor"] intValue], guard = [[job objectForKey:@"guard"] intValue];
    const uint8_t opened = 1;
    BOOL handled = [_session relayClient:fd host:[job objectForKey:@"host"] port:(uint16_t)[[job objectForKey:@"port"] unsignedIntValue]
                                 okReply:[NSData dataWithBytes:&opened length:1] initialData:nil];
    NSString *reason = _session.lastFailure ?: handled ? nil : @"нет ответа";
    @synchronized (self) {
        [_failure release];
        _failure = [reason copy];
    }
    if (!handled) close(fd);
    close(guard);
    [pool drain];
}

- (int)openToHost:(NSString *)host port:(uint16_t)port timeout:(NSTimeInterval)timeout {
    int pair[2], size = VLRelayBufferSize;
    if (!host.length || socketpair(AF_UNIX, SOCK_STREAM, 0, pair) != 0) return -1;
    BOOL ready = YES;
    for (int i = 0; i < 2; i++) {
        setsockopt(pair[i], SOL_SOCKET, SO_SNDBUF, &size, sizeof(size));
        setsockopt(pair[i], SOL_SOCKET, SO_RCVBUF, &size, sizeof(size));
        if (pair[i] >= FD_SETSIZE || fcntl(pair[i], F_SETFD, FD_CLOEXEC) != 0 || OGCoreSocketPrepare(pair[i]) != 0) ready = NO;
    }
    int guard = ready ? OGCoreSocketDuplicate(pair[0]) : -1;
    @synchronized (self) {
        if (_cancelled) ready = NO;
        else if (guard >= 0) _waiting = pair[1];
    }
    if (!ready || guard < 0) {
        close(pair[0]);
        close(pair[1]);
        if (guard >= 0) close(guard);
        return -1;
    }
    NSDictionary *job = [NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithInt:pair[0]], @"descriptor", [NSNumber numberWithInt:guard], @"guard",
                         host, @"host", [NSNumber numberWithUnsignedInt:port], @"port", nil];
    [NSThread detachNewThreadSelector:@selector(serve:) toTarget:self withObject:job];
    uint8_t marker = 0;
    VLSetReceiveTimeout(pair[1], timeout);
    BOOL opened = VLSocketReceive(pair[1], &marker, 1) == 1;
    @synchronized (self) {
        _waiting = -1;
        if (_cancelled) opened = NO;
    }
    if (opened) return pair[1];
    [_session cancel];
    close(pair[1]);
    return -1;
}

@end

@implementation VLESSSession {
    VLESSConfig *_config;
    NSLock *_socketLock;
    int _socketControl;
    BOOL _cancelled;
    NSString *_lastFailure;
    VLProbeResult _dialFailure;
    BOOL _staleResumption;
    int _watchedDescriptor;
    NSUInteger _depth;
    NSMutableArray *_openingRelays;
    VLRelay *_relay;
}

- (instancetype)initWithConfig:(VLESSConfig *)config {
    self = [super init];
    if (self) {
        _config = [config retain];
        _socketLock = [[NSLock alloc] init];
        _socketControl = -1;
        _watchedDescriptor = -1;
        _openingRelays = [[NSMutableArray alloc] init];
    }
    return self;
}

- (VLESSConfig *)config { return _config; }

- (void)dealloc {
    if (_socketControl >= 0) close(_socketControl);
    [_socketLock release];
    [_openingRelays release];
    [_relay release];
    [_config release];
    [_lastFailure release];
    [super dealloc];
}

- (NSString *)lastFailure {
    return [[_lastFailure retain] autorelease];
}

- (void)setFailure:(NSString *)failure {
    if (_lastFailure == failure) return;
    [_lastFailure release];
    _lastFailure = [failure copy];
}

+ (NSString *)descriptionForConnectFailure:(NSInteger)failure {
    switch (failure) {
        case OGCoreConnectNoAddress: return @"DNS: адрес сервера не найден";
        case OGCoreConnectResolveFailed: return @"DNS: не удалось узнать адрес сервера";
        case OGCoreConnectResolveTimedOut: return @"DNS: сервер имён не ответил";
        case OGCoreConnectRefused: return @"TCP: сервер отклонил подключение";
        case OGCoreConnectUnreachable: return @"TCP: сервер недоступен из этой сети";
        case OGCoreConnectTimedOut: return @"TCP: сервер не ответил";
        default: return @"TCP: не удалось подключиться";
    }
}

- (NSString *)protocolName {
    switch (_config.protocol) {
        case VLProtocolTrojan: return @"Trojan";
        case VLProtocolVMess: return @"VMess";
        case VLProtocolShadowsocks: return @"Shadowsocks";
        case VLProtocolSOCKS: return @"SOCKS5";
        case VLProtocolHTTP: return @"HTTP-прокси";
        case VLProtocolAnyTLS: return @"AnyTLS";
        case VLProtocolTUIC: return @"TUIC";
        default: return @"VLESS";
    }
}

- (NSString *)upgradeName {
    return _config.transport == VLTransportWS ? @"WebSocket" : @"HTTPUpgrade";
}

- (void)setUpgradeFailure:(const VLLink *)link {
    if (link->upgradeStatus == 404) [self setFailure:[NSString stringWithFormat:@"%@: путь не найден (HTTP 404)", [self upgradeName]]];
    else if (link->upgradeStatus > 0 && link->upgradeStatus != 101) [self setFailure:[NSString stringWithFormat:@"%@: сервер ответил HTTP %d", [self upgradeName], link->upgradeStatus]];
    else if (link->upgradeStatus < 0) [self setFailure:[NSString stringWithFormat:@"%@: неверный ответ сервера", [self upgradeName]]];
    else [self setFailure:[NSString stringWithFormat:@"%@: сервер не ответил на подключение", [self upgradeName]]];
}

- (void)cancel {
    [_socketLock lock];
    _cancelled = YES;
    if (_socketControl >= 0) shutdown(_socketControl, SHUT_RDWR);
    NSArray *relays = [[_openingRelays copy] autorelease];
    [_socketLock unlock];
    for (VLRelay *relay in relays) [relay cancel];
}

- (BOOL)isCancelled {
    [_socketLock lock];
    BOOL cancelled = _cancelled;
    [_socketLock unlock];
    return cancelled;
}

- (BOOL)watchLink:(VLLink *)link {
    [_socketLock lock];
    int control = OGCoreSocketDuplicate(link->fd);
    if (_socketControl >= 0) close(_socketControl);
    _socketControl = control;
    _watchedDescriptor = link->fd;
    BOOL cancelled = _cancelled || control < 0;
    [_socketLock unlock];
    return !cancelled;
}

- (void)unwatchDescriptor:(int)fd {
    [_socketLock lock];
    if (_watchedDescriptor == fd && _socketControl >= 0) {
        close(_socketControl);
        _socketControl = -1;
        _watchedDescriptor = -1;
    }
    [_socketLock unlock];
}

- (void)setDepth:(NSUInteger)depth {
    _depth = depth;
}

- (void)setRelay:(VLRelay *)relay {
    [_socketLock lock];
    VLRelay *previous = _relay;
    _relay = [relay retain];
    [_socketLock unlock];
    [previous release];
}

- (void)noteRelayFailure {
    [_socketLock lock];
    VLRelay *relay = [_relay retain];
    [_socketLock unlock];
    NSString *reason = relay.failure;
    [relay release];
    if (reason.length) [self setFailure:[NSString stringWithFormat:@"Первый сервер: %@", reason]];
}

- (NSString *)refusalOfRelay:(VLESSConfig *)relayConfig {
    if (!relayConfig) return @"ссылка не распознана";
    if (_depth >= VLESSChainDepthLimit) return @"слишком длинная цепочка серверов";
    if (relayConfig.protocol == VLProtocolWireGuard) return @"WireGuard не может быть первым сервером";
    if ([relayConfig.identityLine isEqualToString:_config.identityLine]) return @"серверы в цепочке замыкаются друг на друга";
    return [relayConfig unsupportedReason];
}

- (int)connectToHost:(NSString *)host port:(uint16_t)port timeout:(NSTimeInterval)timeout {
    NSString *relayLine = [VLESSChain relayLineForConfig:_config];
    [self setRelay:nil];
    if (!relayLine) {
        OGCoreConnectFailure connectFailure = OGCoreConnectOK;
        int fd = VLConnectTCP(host, port, timeout, &connectFailure);
        if (fd < 0) [self setFailure:[VLESSSession descriptionForConnectFailure:connectFailure]];
        return fd;
    }
    VLESSConfig *relayConfig = [VLESSConfig configFromURI:relayLine];
    NSString *refusal = [self refusalOfRelay:relayConfig];
    if (refusal) {
        [self setFailure:[NSString stringWithFormat:@"Первый сервер: %@", refusal]];
        return -1;
    }
    VLRelay *relay = [[[VLRelay alloc] initWithConfig:relayConfig depth:_depth + 1] autorelease];
    [_socketLock lock];
    BOOL cancelled = _cancelled;
    if (!cancelled) [_openingRelays addObject:relay];
    [_socketLock unlock];
    if (cancelled) return -1;
    int fd = [relay openToHost:host port:port timeout:timeout];
    [_socketLock lock];
    [_openingRelays removeObjectIdenticalTo:relay];
    [_socketLock unlock];
    [self setRelay:relay];
    if (fd >= 0) return VLAcceptedDescriptor(fd, timeout);
    [self setFailure:@"Первый сервер: нет ответа"];
    [self noteRelayFailure];
    return -1;
}

- (BOOL)openShadowOnLink:(VLLink *)link timeout:(NSTimeInterval)timeout failure:(VLProbeResult *)failure {
    OGShadowTLSOptions options;
    OGCoreTLSReport report;
    OGShadowTLSFailure reason = OGShadowTLSFailureNone;
    memset(&options, 0, sizeof(options));
    options.serverName = [_config.shadowTLSHost UTF8String];
    options.password = [_config.shadowTLSPassword UTF8String];
    options.profile = OGCoreTLSProfileNamed([_config.fingerprint UTF8String]);
    options.trust = VLTrustedRoots();
    options.timeoutSeconds = (int)MAX(timeout, 1.0);
    if (options.serverName && options.password) link->shadow = OGShadowTLSOpen(link->fd, &options, &report, &reason);
    if (!link->shadow) {
        BOOL silent = reason == OGShadowTLSFailureHandshake && (report.status == OGCoreTLSStatusIO || report.status == OGCoreTLSStatusTimeout);
        VLSessionLog(@"[vless] %@: ShadowTLS не встал: %d, %d", _config.name, (int)reason, reason == OGShadowTLSFailureHandshake ? (int)report.status : 0);
        [self setFailure:reason == OGShadowTLSFailureIdentity ? @"ShadowTLS: сервер не подтвердил пароль"
                       : reason == OGShadowTLSFailureVersion ? @"ShadowTLS: сайт маскировки не поддерживает TLS 1.3"
                       : reason == OGShadowTLSFailureHandshake ? [@"ShadowTLS: " stringByAppendingString:VLTLSFailureDescription(&report)]
                       : @"ShadowTLS: не удалось начать соединение"];
        if (failure) *failure = silent ? VLProbeNoRoute : reason == OGShadowTLSFailureIdentity ? VLProbeRejected : VLProbeTLSFailed;
        VLLinkClose(link);
        return NO;
    }
    if (_config.security == VLSecurityNone) return YES;
    int inner = OGShadowTLSDetach(link->shadow);
    if (inner >= 0) {
        link->shadow = NULL;
        link->fd = VLAcceptedDescriptor(inner, timeout);
        if (inner < FD_SETSIZE && [self watchLink:link]) return YES;
    } else [self setFailure:@"ShadowTLS: не удалось начать соединение"];
    if (failure) *failure = VLProbeNoRoute;
    VLLinkClose(link);
    return NO;
}

- (BOOL)openAnyTLSLink:(VLLink *)link timeout:(NSTimeInterval)timeout shared:(BOOL)shared failure:(VLProbeResult *)failure {
    const char *password = [_config.password UTF8String];
    const char *identity = [[NSString stringWithFormat:@"%@|%@", [_config carrierIdentity], _config.password] UTF8String];
    OGAnyTLSClient *client = password && identity && [_config isSupported] ? OGAnyTLSClientShared(identity, password) : NULL;
    VLLinkReset(link);
    if (!client) {
        if (failure) *failure = VLProbeUnsupported;
        return NO;
    }
    if (shared && ![self isCancelled]) link->any = OGAnyTLSClientReuse(client);
    if (link->any) {
        link->owner = self;
        link->fd = OGAnyTLSDescriptor(link->any);
        OGAnyTLSClientRelease(client);
        if (link->fd < FD_SETSIZE && [self watchLink:link]) return YES;
        VLLinkClose(link);
        if (failure) *failure = VLProbeNoRoute;
        return NO;
    }
    if ([self openStream:link timeout:timeout vision:NO alpn:nil failure:failure]) {
        link->any = OGAnyTLSClientAttach(client, link->fd, link->tls, shared);
        if (link->any) {
            link->tls = NULL;
            link->owner = self;
        } else {
            [self setFailure:@"AnyTLS: сервер разорвал соединение"];
            [self noteRelayFailure];
            VLLinkClose(link);
            if (failure) *failure = VLProbeNoRoute;
        }
    }
    OGAnyTLSClientRelease(client);
    return link->any != NULL;
}

- (void)noteFailureOfLink:(const VLLink *)link {
    if (link->any) {
        const char *text = OGAnyTLSMessage(link->any);
        NSString *message = text[0] ? [NSString stringWithUTF8String:text] : nil;
        NSString *suffix = message.length ? [@": " stringByAppendingString:message] : @"";
        switch (OGAnyTLSStreamFailure(link->any)) {
            case OGAnyTLSFailureRefused: [self setFailure:[NSString stringWithFormat:@"AnyTLS: сервер не открыл соединение%@", suffix]]; break;
            case OGAnyTLSFailureAlert: [self setFailure:[NSString stringWithFormat:@"AnyTLS: сервер закрыл сеанс%@", suffix]]; break;
            case OGAnyTLSFailureProtocol: [self setFailure:@"AnyTLS: сервер ответил не по протоколу"]; break;
            case OGAnyTLSFailureSilent: [self setFailure:@"AnyTLS: сервер перестал отвечать"]; break;
            case OGAnyTLSFailureClosed: [self setFailure:@"AnyTLS: сервер разорвал соединение, проверьте пароль"]; break;
            default: break;
        }
    }
    [self noteRelayFailure];
}

- (BOOL)openUploadStream:(OGCoreStream *)stream http11:(BOOL *)http11 {
    VLLink *link = calloc(1, sizeof(VLLink));
    VLProbeResult failure = VLProbeNoRoute;
    if (!link) return NO;
    if (![self openStream:link timeout:10.0 vision:NO alpn:nil failure:&failure]) {
        free(link);
        return NO;
    }
    *http11 = VLXHTTPUsesHTTP11(_config, link->alpn);
    VLStreamForLink(link, stream, YES);
    return YES;
}

- (BOOL)openSecondaryStream:(OGCoreStream *)stream {
    VLLink *link = calloc(1, sizeof(VLLink));
    VLProbeResult failure = VLProbeNoRoute;
    if (!link) return NO;
    if (![self openStream:link timeout:10.0 vision:NO alpn:[NSArray arrayWithObject:@"http/1.1"] failure:&failure]) {
        free(link);
        return NO;
    }
    VLStreamForLink(link, stream, YES);
    return YES;
}

- (BOOL)attachTransportToLink:(VLLink *)link download:(VLESSConfig *)download {
    VLTransportOptions options;
    OGCoreStream primary;
    if (![_config fillTransportOptions:&options]) return NO;
    if (_config.transport == VLTransportXHTTP) options.http11 = VLXHTTPUsesHTTP11(_config, link->alpn);
    VLStreamForLink(link, &primary, NO);
    if (download) {
        VLTransportOptions downloadOptions;
        OGCoreStream upload;
        BOOL uploadHTTP11 = NO;
        if (![download fillTransportOptions:&downloadOptions]) return NO;
        downloadOptions.http11 = VLXHTTPUsesHTTP11(download, link->alpn);
        if (![self openUploadStream:&upload http11:&uploadHTTP11]) {
            VLSessionLog(@"[vless] %@: канал отправки XHTTP не открылся", _config.name);
            return NO;
        }
        options.http11 = uploadHTTP11;
        link->transport = VLTransportCreateSplit(&options, &downloadOptions, &primary, &upload, VLOpenSecondaryStream, self);
        if (link->transport && ![self watchLink:link]) return NO;
    } else {
        link->transport = VLTransportCreate(&options, &primary, VLOpenSecondaryStream, self);
    }
    if (!link->transport) {
        VLSessionLog(@"[vless] %@: транспорт %@ не поднялся", _config.name, _config.transport == VLTransportGRPC ? @"gRPC" : @"XHTTP");
        return NO;
    }
    return YES;
}

- (int)dialSharedStream:(OGCoreStream *)stream download:(BOOL)download {
    VLESSConfig *config = download ? [_config downloadConfig] : _config;
    VLESSSession *dialer = [[VLESSSession alloc] initWithConfig:config];
    dialer->_depth = _depth;
    VLLink *link = calloc(1, sizeof(VLLink));
    VLProbeResult failure = VLProbeNoRoute;
    int dialed = 0;
    if (link && ![self isCancelled] && [dialer openStream:link timeout:10.0 vision:NO alpn:nil failure:&failure]) {
        if (config.security == VLSecurityTLS && strcmp(link->alpn, "h2") != 0) {
            VLLinkClose(link);
            dialed = -1;
        } else {
            VLStreamForLink(link, stream, YES);
            link = NULL;
            dialed = 1;
        }
    } else {
        _dialFailure = failure;
        if (dialer.lastFailure) [self setFailure:download ? [NSString stringWithFormat:@"Канал скачивания: %@", dialer.lastFailure] : dialer.lastFailure];
    }
    free(link);
    [dialer release];
    return dialed;
}

- (void)armVision:(VLLink *)link {
    if (![_config usesVision] || VLParseUUID([_config.uuid UTF8String], link->vision.uuid) != VLESSOk) return;
    link->vision.active = 1;
    link->vision.padOut = 1;
}

- (int)openSharedLink:(VLLink *)link vision:(BOOL)vision failure:(VLProbeResult *)failure {
    VLESSConfig *download = [_config downloadConfig];
    VLTransportOptions options, downloadOptions;
    const char *identity = [[_config carrierIdentity] UTF8String];
    const char *downloadIdentity = [[download carrierIdentity] UTF8String];
    if (![_config usesHTTPTransport] || ![_config isSupported] || !VLSharesConnections(_config) || (download && !VLSharesConnections(download)) ||
        !identity || (download && !downloadIdentity) ||
        ![_config fillTransportOptions:&options] || (download && ![download fillTransportOptions:&downloadOptions])) return -1;
    VLMuxPool *pool = VLMuxPoolShared(identity, &options.mux);
    VLMuxPool *downloadPool = download ? VLMuxPoolShared(downloadIdentity, &downloadOptions.mux) : NULL;
    if (!pool || (download && !downloadPool) || VLMuxPoolClassic(pool) || (downloadPool && VLMuxPoolClassic(downloadPool))) {
        VLMuxPoolRelease(pool);
        VLMuxPoolRelease(downloadPool);
        return -1;
    }
    int classic = 0;
    VLLinkReset(link);
    _dialFailure = VLProbeRejected;
    link->transport = VLTransportCreatePooled(&options, download ? &downloadOptions : NULL, pool, downloadPool, VLDialSharedStream, self, &classic);
    if (!link->transport && classic) {
        pool = VLMuxPoolShared(identity, &options.mux);
        downloadPool = download ? VLMuxPoolShared(downloadIdentity, &downloadOptions.mux) : NULL;
        if (pool) VLMuxPoolSetClassic(pool);
        if (downloadPool) VLMuxPoolSetClassic(downloadPool);
        VLMuxPoolRelease(pool);
        VLMuxPoolRelease(downloadPool);
        return -1;
    }
    if (link->transport) link->fd = OGCoreSocketDuplicate(VLTransportDescriptor(link->transport));
    if (link->transport && link->fd >= 0 && link->fd < FD_SETSIZE && [self watchLink:link]) {
        if (vision) [self armVision:link];
        return 1;
    }
    if (!_lastFailure) [self setFailure:_config.transport == VLTransportGRPC ? @"gRPC: транспорт не поднялся" : @"XHTTP: транспорт не поднялся"];
    if (failure) *failure = link->transport ? VLProbeNoRoute : _dialFailure;
    VLLinkClose(link);
    return 0;
}

- (BOOL)openCarrier:(VLLink *)link timeout:(NSTimeInterval)timeout vision:(BOOL)vision failure:(VLProbeResult *)failure {
    VLESSConfig *download = [_config downloadConfig];
    if (download) {
        VLESSSession *downloader = [[VLESSSession alloc] initWithConfig:download];
        downloader->_depth = _depth;
        BOOL opened = [downloader openStream:link timeout:timeout vision:NO alpn:nil failure:failure];
        if (!opened) [self setFailure:[NSString stringWithFormat:@"Канал скачивания: %@", downloader.lastFailure ?: @"не подключился"]];
        [downloader release];
        if (!opened) return NO;
        if (![self watchLink:link]) {
            VLLinkClose(link);
            if (failure) *failure = VLProbeNoRoute;
            return NO;
        }
    } else if (![self openStream:link timeout:timeout vision:vision alpn:nil failure:failure]) return NO;
    if ([_config usesHTTPTransport]) {
        if ([self attachTransportToLink:link download:download]) return YES;
        [self setFailure:_config.transport == VLTransportGRPC ? @"gRPC: транспорт не поднялся" : @"XHTTP: транспорт не поднялся"];
        VLLinkClose(link);
        if (failure) *failure = VLProbeRejected;
        return NO;
    }
    if (_config.transport != VLTransportWS && _config.transport != VLTransportHTTPUpgrade) return YES;
    if ([self upgradeLink:link]) return YES;
    [self setUpgradeFailure:link];
    VLLinkClose(link);
    if (failure) *failure = VLProbeRejected;
    return NO;
}

- (BOOL)secureLink:(VLLink *)link failure:(VLProbeResult *)failure {
    const char *encryption = [_config.encryption UTF8String];
    if (_config.protocol != VLProtocolVLESS || VLEncryptionIsPlain(encryption)) return YES;
    NSString *scope = [NSString stringWithFormat:@"%@|%u|%@", _config.host, _config.port, _config.uuid];
    OGCoreStream lower = {link, VLCarrierRead, VLCarrierWrite, NULL, NULL, NULL};
    VLEncryptionFailure reason = VLEncryptionFailureKey;
    link->encryptionClient = VLEncryptionClientShared([scope UTF8String], encryption, VLEncryptionHardwareAES());
    link->encryption = link->encryptionClient ? VLEncryptionOpen(link->encryptionClient, &lower, &reason) : NULL;
    if (link->encryption) return YES;
    VLSessionLog(@"[vless] %@: VLESS Encryption не встал: %d", _config.name, (int)reason);
    [self setFailure:reason == VLEncryptionFailureIO ? @"VLESS Encryption: сервер не ответил"
                   : reason == VLEncryptionFailureReply ? @"VLESS Encryption: сервер не принял ключ" : @"VLESS Encryption: некорректный ключ"];
    if (failure) *failure = reason == VLEncryptionFailureIO ? VLProbeNoRoute : VLProbeRejected;
    VLLinkClose(link);
    return NO;
}

- (BOOL)openLink:(VLLink *)link timeout:(NSTimeInterval)timeout vision:(BOOL)vision shared:(BOOL)shared failure:(VLProbeResult *)failure {
    if (_config.protocol == VLProtocolAnyTLS) return [self openAnyTLSLink:link timeout:timeout shared:shared failure:failure];
    int pooled = shared ? [self openSharedLink:link vision:vision failure:failure] : -1;
    if (pooled == 0 || (pooled < 0 && ![self openCarrier:link timeout:timeout vision:vision failure:failure])) return NO;
    return [self secureLink:link failure:failure];
}

- (void)noteClosingLink:(const VLLink *)link {
    if (link->encryption && VLEncryptionStale(link->encryption)) _staleResumption = YES;
}

- (BOOL)upgradeLink:(VLLink *)link {
    BOOL websocket = _config.transport == VLTransportWS;
    NSString *host = _config.hostHeader.length ? _config.hostHeader : (_config.sni.length ? _config.sni : _config.host);
    if ([host rangeOfString:@":"].location != NSNotFound && ![host hasPrefix:@"["]) host = [NSString stringWithFormat:@"[%@]", host];
    NSString *path = _config.path.length ? _config.path : @"/";
    if (![path hasPrefix:@"/"]) path = [@"/" stringByAppendingString:path];
    uint8_t nonce[16];
    for (size_t i = 0; i < sizeof(nonce); i += 4) {
        uint32_t value = arc4random();
        memcpy(nonce + i, &value, 4);
    }
    char key[32];
    EVP_EncodeBlock((unsigned char *)key, nonce, sizeof(nonce));
    NSString *request = [NSString stringWithFormat:@"GET %@ HTTP/1.1\r\nHost: %@\r\n"
        "User-Agent: Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1\r\n"
        "Connection: Upgrade\r\nUpgrade: websocket\r\nSec-WebSocket-Key: %s\r\nSec-WebSocket-Version: 13\r\n", path, host, key];
    const char *requestBytes = [request UTF8String];
    const char *earlyHeader = [_config.earlyDataHeader UTF8String];
    if (!requestBytes || !earlyHeader || strlen(earlyHeader) >= sizeof(link->earlyHeader) || strpbrk(earlyHeader, "\r\n:")) return NO;
    link->upgradeRequest = strdup(requestBytes);
    if (!link->upgradeRequest) return NO;
    char seed[64];
    uint8_t digest[SHA_DIGEST_LENGTH];
    snprintf(seed, sizeof(seed), "%s258EAFA5-E914-47DA-95CA-C5AB0DC85B11", key);
    SHA1((const unsigned char *)seed, strlen(seed), digest);
    EVP_EncodeBlock((unsigned char *)link->upgradeAccept, digest, sizeof(digest));
    strcpy(link->earlyHeader, earlyHeader);
    link->earlyLimit = (size_t)MIN(_config.earlyData, (NSInteger)65536);
    link->upgradeWebSocket = websocket;
    link->heartbeat = websocket ? (int)MIN(_config.heartbeatPeriod, (NSInteger)3600) : 0;
    link->upgradeState = VLUpgradeDeferred;
    if (_config.earlyData > 0) return YES;
    if (!VLLinkFinishUpgrade(link, NULL, 0, NULL)) return NO;
    return link->upgradeState == VLUpgradeNone || VLLinkReadUpgradeResponse(link);
}

- (NSArray *)offeredALPN:(NSArray *)alpnOverride {
    if (alpnOverride.count) return alpnOverride;
    if (_config.transport == VLTransportWS || _config.transport == VLTransportHTTPUpgrade) return [NSArray arrayWithObject:@"http/1.1"];
    if (_config.alpn.count) return _config.alpn;
    if (_config.transport == VLTransportGRPC) return [NSArray arrayWithObject:@"h2"];
    if (_config.transport == VLTransportXHTTP) return [NSArray arrayWithObjects:@"h2", @"http/1.1", nil];
    return nil;
}

- (BOOL)openStream:(VLLink *)link timeout:(NSTimeInterval)timeout vision:(BOOL)vision alpn:(NSArray *)alpnOverride failure:(VLProbeResult *)failure {
    NSArray *offeredALPN = [self offeredALPN:alpnOverride];
    VLLinkReset(link);
    if (vision) [self armVision:link];

    [_socketLock lock];
    BOOL alreadyCancelled = _cancelled;
    [_socketLock unlock];
    if (alreadyCancelled || ![_config isSupported]) {
        if (failure) *failure = alreadyCancelled ? VLProbeNoRoute : VLProbeUnsupported;
        return NO;
    }
    BOOL shadowed = [_config usesShadowTLS] && _config.shadowTLSPort;
    link->fd = [self connectToHost:shadowed ? _config.shadowTLSAddress : _config.host port:shadowed ? _config.shadowTLSPort : _config.port timeout:timeout];
    if (link->fd < 0) {
        if (failure) *failure = VLProbeNoRoute;
        return NO;
    }

    if (![self watchLink:link]) {
        VLLinkClose(link);
        if (failure) *failure = VLProbeNoRoute;
        return NO;
    }
    if ([_config usesShadowTLS] && ![self openShadowOnLink:link timeout:timeout failure:failure]) {
        [self noteRelayFailure];
        return NO;
    }
    if (_config.security == VLSecurityNone) return YES;

    BOOL reality = _config.security == VLSecurityReality;
    uint8_t realityKey[32], shortID[8], version[3] = {0};
    OGCoreTLSOptions options;
    OGCoreTLSReport report;
    const char *names[OGCoreTLSHelloNameLimit];
    NSString *sni = _config.sni.length ? _config.sni : _config.host;
    memset(&options, 0, sizeof(options));
    memset(&report, 0, sizeof(report));
    memset(shortID, 0, sizeof(shortID));
    if (reality) {
        size_t keyLength = 0;
        if (!VLDecodeBase64Bytes([_config.publicKey UTF8String], [_config.publicKey lengthOfBytesUsingEncoding:NSUTF8StringEncoding], realityKey, sizeof(realityKey), &keyLength) || keyLength != sizeof(realityKey) ||
            !VLDecodeHexBytes([_config.shortID UTF8String], [_config.shortID lengthOfBytesUsingEncoding:NSUTF8StringEncoding], shortID, sizeof(shortID))) {
            if (failure) *failure = VLProbeUnsupported;
            VLLinkClose(link);
            return NO;
        }
        options.realityKey = realityKey;
        options.realityShortID = shortID;
        NSArray *parts = [_config.xrayVersion componentsSeparatedByString:@"."];
        if (parts.count == 3) {
            for (NSUInteger i = 0; i < 3; i++) version[i] = (uint8_t)[[parts objectAtIndex:i] integerValue];
            options.realityVersion = version;
        }
    }
    for (NSString *name in offeredALPN) {
        const char *bytes = [name UTF8String];
        if (!bytes || !bytes[0] || strlen(bytes) > 255 || options.nameCount == OGCoreTLSHelloNameLimit) continue;
        names[options.nameCount++] = bytes;
    }
    options.names = names;
    options.serverName = [sni UTF8String];
    options.profile = OGCoreTLSProfileNamed([_config.fingerprint UTF8String]);
    options.insecure = _config.allowInsecure;
    options.trust = VLTrustedRoots();
    options.timeoutSeconds = (int)MAX(timeout, 1.0);
    link->tls = options.serverName ? OGCoreTLSConnect(link->fd, &options, &report) : NULL;
    if (!link->tls) {
        if (reality) {
            BOOL silent = report.status == OGCoreTLSStatusIO || report.status == OGCoreTLSStatusTimeout;
            VLSessionLog(@"[vless] REALITY с %@ (%@) не встал: %d", _config.host, sni, (int)report.status);
            [self setFailure:silent ? @"REALITY: сервер не ответил" : report.status == OGCoreTLSStatusIdentity ? @"REALITY: сервер не принял ключ" : @"REALITY: рукопожатие не удалось"];
            if (failure) *failure = silent ? VLProbeNoRoute : report.status == OGCoreTLSStatusIdentity ? VLProbeRejected : VLProbeTLSFailed;
        } else {
            VLSessionLog(@"[vless] TLS не встал с %@ (%@)", _config.host, sni);
            [self setFailure:VLTLSFailureDescription(&report)];
            if (failure) *failure = VLProbeTLSFailed;
        }
        [self noteRelayFailure];
        VLLinkClose(link);
        return NO;
    }
    if (!reality && [VLESSCertificateTrust appliesToConfig:_config]) {
        NSString *certificate = report.certificateKnown ? VLHexString(report.certificate, sizeof(report.certificate)) : nil;
        if (![[VLESSCertificateTrust shared] acceptCertificate:certificate forConfig:_config verified:report.verified != 0]) {
            VLSessionLog(@"[vless] %@: сертификат %@ изменился", _config.host, sni);
            [self setFailure:VLCertificateChangedFailure];
            if (failure) *failure = VLProbeTLSFailed;
            VLLinkClose(link);
            return NO;
        }
    }
    VLSessionLog(@"[vless] %@: %s, %s", _config.host, OGCoreTLSVersionName(report.version), OGCoreTLSCipherName(report.cipher));
    if (reality) strcpy(link->alpn, "h2");
    else if (strlen(report.name) < sizeof(link->alpn)) strcpy(link->alpn, report.name);
    return YES;
}

- (BOOL)sendProxyHeaderOn:(VLLink *)link host:(NSString *)host port:(uint16_t)port command:(VLCommand)command
                  payload:(const uint8_t *)payload length:(size_t)payloadLength {
    const char *target = [host UTF8String];
    if (!target) return NO;
    link->responseless = YES;
    if (_config.protocol == VLProtocolAnyTLS) return link->any && OGAnyTLSOpen(link->any, command == VLCmdUDP, target, port, payload, payloadLength) != 0;
    if (_config.protocol == VLProtocolSOCKS || _config.protocol == VLProtocolHTTP) {
        OGCoreStream stream;
        VLStreamForLink(link, &stream, NO);
        const char *username = [_config.username UTF8String] ?: "";
        const char *password = [_config.password UTF8String] ?: "";
        BOOL connected = _config.protocol == VLProtocolSOCKS
            ? OGProxySOCKSConnect(&stream, username, password, 0, target, port, NULL, 0, NULL) != 0
            : OGProxyHTTPConnect(&stream, username, password, target, port) != 0;
        if (!connected) {
            VLSessionLog(@"[vless] %@: прокси не открыл соединение до %@:%u", _config.name, host, port);
            [self setFailure:[NSString stringWithFormat:@"%@: прокси не открыл соединение", [self protocolName]]];
            [self noteRelayFailure];
            return NO;
        }
        return !payloadLength || VLLinkWriteRaw(link, payload, payloadLength);
    }
    OGProxyCodecOptions options;
    if (![_config fillCodecOptions:&options]) return NO;
    if (_config.protocol == VLProtocolShadowsocks && command == VLCmdUDP) {
        uint8_t request[OGDatagramStreamRequestLimit];
        size_t requestLength = OGDatagramStreamRequest(request, sizeof(request), target, port);
        NSMutableData *joined = [NSMutableData dataWithBytes:request length:requestLength];
        if (!requestLength) return NO;
        if (payloadLength) [joined appendBytes:payload length:payloadLength];
        link->codec = OGProxyCodecCreate(&options, 0, OGDatagramStreamHost, OGDatagramStreamPort);
        return link->codec && VLLinkWriteEncoded(link, joined.bytes, joined.length);
    }
    link->codec = OGProxyCodecCreate(&options, command == VLCmdUDP, target, port);
    if (!link->codec) return NO;
    return VLLinkWriteEncoded(link, payload, payloadLength);
}

- (BOOL)sendHeaderOn:(VLLink *)link host:(NSString *)host port:(uint16_t)port command:(VLCommand)command
             payload:(const uint8_t *)payload length:(size_t)payloadLength {
    if (_config.protocol != VLProtocolVLESS)
        return [self sendProxyHeaderOn:link host:host port:port command:command payload:payload length:payloadLength];
    VLESSRequest request;
    memset(&request, 0, sizeof(request));
    if (VLParseUUID([_config.uuid UTF8String], request.uuid) != VLESSOk) return NO;
    request.command = command;

    request.flow = link->vision.active ? "xtls-rprx-vision" : NULL;
    if (VLDestinationFromHost([host UTF8String], port, &request.destination) != VLESSOk) return NO;

    uint8_t header[512];
    size_t headerLength = 0;
    if (VLBuildRequest(&request, header, sizeof(header), &headerLength) != VLESSOk) return NO;

    if (payloadLength) {
        size_t cap = headerLength + payloadLength + 16 + 5 + 256;
        uint8_t *joined = malloc(cap);
        if (!joined) return NO;
        memcpy(joined, header, headerLength);
        size_t total = headerLength;
        BOOL ok;
        if (link->vision.active && link->vision.padOut) {
            size_t n = VLVisionFrame(&link->vision, payload, payloadLength,
                                     joined + headerLength, cap - headerLength);
            if (!n) { free(joined); return NO; }
            total += n;
            ok = VLLinkWriteRaw(link, joined, total);
        } else {
            memcpy(joined + headerLength, payload, payloadLength);
            total += payloadLength;
            ok = VLLinkWrite(link, joined, total);
        }
        free(joined);
        return ok;
    }
    return VLLinkWriteRaw(link, header, headerLength);
}

static NSMutableDictionary *VLHysteriaClients;
static NSMutableDictionary *VLTuicClients;

typedef struct {
    OGHysteriaClient *hysteria;
    OGTuicClient *tuic;
} VLQUICClient;

typedef struct {
    OGHysteriaBridge *hysteria;
    OGTuicBridge *tuic;
} VLQUICBridge;

typedef struct {
    OGHysteriaUDPSession *hysteria;
    OGTuicUDPSession *tuic;
} VLQUICDatagrams;

static BOOL VLQUICClientIsOpen(VLQUICClient client) {
    return client.hysteria || client.tuic;
}

static BOOL VLQUICClientAlive(VLQUICClient client) {
    return client.tuic ? OGTuicClientAlive(client.tuic) : OGHysteriaClientAlive(client.hysteria);
}

static void VLQUICClientRelease(VLQUICClient client) {
    OGHysteriaClientRelease(client.hysteria);
    OGTuicClientRelease(client.tuic);
}

static VLQUICBridge VLQUICBridgeStart(VLQUICClient client, int fd, NSString *host, uint16_t port, const uint8_t *initial, size_t length) {
    VLQUICBridge bridge = {NULL, NULL};
    const char *target = [host UTF8String];
    if (!target) return bridge;
    if (client.tuic) bridge.tuic = OGTuicTCPStart(client.tuic, fd, target, port, initial, length);
    else bridge.hysteria = OGHysteriaTCPStart(client.hysteria, fd, target, port, initial, length);
    return bridge;
}

static BOOL VLQUICBridgeIsOpen(VLQUICBridge bridge) {
    return bridge.hysteria || bridge.tuic;
}

static BOOL VLQUICBridgeWait(VLQUICBridge bridge) {
    if (bridge.tuic) return OGTuicTCPWait(bridge.tuic) != 0;
    return bridge.hysteria && OGHysteriaTCPWait(bridge.hysteria) != 0;
}

static VLQUICDatagrams VLQUICDatagramsOpen(VLQUICClient client) {
    VLQUICDatagrams datagrams = {NULL, NULL};
    if (client.tuic) datagrams.tuic = OGTuicUDPOpen(client.tuic);
    else if (client.hysteria) datagrams.hysteria = OGHysteriaUDPOpen(client.hysteria);
    return datagrams;
}

static int VLQUICDatagramsDescriptor(VLQUICDatagrams datagrams) {
    return datagrams.tuic ? OGTuicUDPDescriptor(datagrams.tuic) : datagrams.hysteria ? OGHysteriaUDPDescriptor(datagrams.hysteria) : -1;
}

static void VLQUICDatagramsSend(VLQUICDatagrams datagrams, const char *host, uint16_t port, const uint8_t *payload, size_t length) {
    if (datagrams.tuic) OGTuicUDPSend(datagrams.tuic, host, port, payload, length);
    else OGHysteriaUDPSend(datagrams.hysteria, host, port, payload, length);
}

static void VLQUICDatagramsClose(VLQUICDatagrams datagrams) {
    if (datagrams.tuic) OGTuicUDPClose(datagrams.tuic);
    if (datagrams.hysteria) OGHysteriaUDPClose(datagrams.hysteria);
}

static const char *VLTrustedCertificateBundle(void) {
    static char *bundle;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        size_t first = strlen(MTOnegramCoreTLSRoots), second = strlen(OGCoreTLSRoots);
        bundle = malloc(first + second + 1);
        if (!bundle) return;
        memcpy(bundle, MTOnegramCoreTLSRoots, first);
        memcpy(bundle + first, OGCoreTLSRoots, second + 1);
    });
    return bundle;
}

static NSString *VLQUICFailure(const char *message) {
    NSString *reason = [NSString stringWithUTF8String:message];
    return reason.length ? [[[reason substringToIndex:1] uppercaseString] stringByAppendingString:[reason substringFromIndex:1]] : @"Сервер не ответил";
}

- (OGHysteriaClient *)hysteriaClient {
    uint64_t uploadRate = _config.uploadRate;
    uint64_t downloadRate = _config.downloadRate;
    NSString *remembered = [[VLESSCertificateTrust shared] rememberedCertificateForConfig:_config];
    NSString *key = [NSString stringWithFormat:@"%lu|%@|%u|%@|%@|%@|%ld|%ld|%@|%@|%d|%@|%ld|%llu|%llu|%@", OGCoreSocketNetworkGeneration(), _config.host, _config.port, _config.password,
                     _config.sni, _config.method, (long)_config.obfsPacketMinimum, (long)_config.obfsPacketMaximum, _config.obfsPassword, _config.pinnedCertificate, (int)_config.allowInsecure, _config.hopPorts, (long)_config.hopInterval,
                     (unsigned long long)uploadRate, (unsigned long long)downloadRate, remembered ?: @""];
    @synchronized ([VLESSSession class]) {
        if (!VLHysteriaClients) VLHysteriaClients = [[NSMutableDictionary alloc] init];
        for (NSString *known in [VLHysteriaClients allKeys]) {
            OGHysteriaClient *candidate = [[VLHysteriaClients objectForKey:known] pointerValue];
            if (OGHysteriaClientAlive(candidate)) continue;
            [VLHysteriaClients removeObjectForKey:known];
            OGHysteriaClientRelease(candidate);
        }
        OGHysteriaClient *client = [[VLHysteriaClients objectForKey:key] pointerValue];
        if (client) {
            OGHysteriaClientRetain(client);
            return client;
        }
    }
    if ([self isCancelled]) return NULL;
    OGHysteriaOptions options;
    memset(&options, 0, sizeof(options));
    const char *host = [_config.host UTF8String], *sni = [_config.sni UTF8String], *auth = [_config.password UTF8String];
    const char *obfs = _config.method.length ? [_config.obfsPassword UTF8String] : "";
    if (!host || strlen(host) >= sizeof(options.host) || !sni || strlen(sni) >= sizeof(options.serverName) ||
        !auth || strlen(auth) >= sizeof(options.auth) || !obfs || strlen(obfs) >= sizeof(options.obfsPassword)) {
        [self setFailure:@"Неверные параметры сервера"];
        return NULL;
    }
    strcpy(options.host, host);
    strcpy(options.serverName, sni);
    strcpy(options.auth, auth);
    strcpy(options.obfsPassword, obfs);
    options.fragmentsHandshake = [_config.method isEqualToString:@"gecko"];
    options.fragmentMinimum = (uint16_t)_config.obfsPacketMinimum;
    options.fragmentMaximum = (uint16_t)_config.obfsPacketMaximum;
    options.port = _config.port;
    for (NSArray *range in [_config hopPortRanges]) {
        if (options.hopPortCount >= sizeof(options.hopPorts) / sizeof(options.hopPorts[0])) break;
        options.hopPorts[options.hopPortCount][0] = (uint16_t)[[range objectAtIndex:0] integerValue];
        options.hopPorts[options.hopPortCount][1] = (uint16_t)[[range objectAtIndex:1] integerValue];
        options.hopPortCount++;
    }
    options.hopInterval = _config.hopInterval > 0 ? (uint32_t)MIN(_config.hopInterval, 3600) * 1000 : 0;
    options.uploadRate = uploadRate;
    options.downloadRate = downloadRate;
    options.insecure = _config.allowInsecure;
    options.hasPin = _config.pinnedCertificate.length == 64 && VLDecodeHexBytes([_config.pinnedCertificate UTF8String], 64, options.pin, sizeof(options.pin));
    options.hasRememberedCertificate = remembered.length == 64 && VLDecodeHexBytes([remembered UTF8String], 64, options.rememberedCertificate, sizeof(options.rememberedCertificate));
    options.trustedCertificates = VLTrustedCertificateBundle();
    char message[256] = "";
    OGHysteriaCertificate certificate;
    memset(&certificate, 0, sizeof(certificate));
    OGHysteriaClient *client = OGHysteriaClientCreate(&options, &certificate, message, sizeof(message));
    if ([VLESSCertificateTrust appliesToConfig:_config] && certificate.observed) {
        NSString *observed = VLHexString(certificate.certificate, sizeof(certificate.certificate));
        if (client) [[VLESSCertificateTrust shared] acceptCertificate:observed forConfig:_config verified:YES];
        else if (certificate.changed) {
            [[VLESSCertificateTrust shared] recordChangedCertificate:observed forConfig:_config];
            VLSessionLog(@"[vless] %@: сертификат Hysteria2 изменился", _config.name);
            [self setFailure:VLCertificateChangedFailure];
            return NULL;
        }
    }
    if (!client) {
        VLSessionLog(@"[vless] %@: Hysteria2 не подключился: %@", _config.name, VLQUICFailure(message));
        [self setFailure:VLQUICFailure(message)];
        return NULL;
    }
    @synchronized ([VLESSSession class]) {
        OGHysteriaClient *existing = [[VLHysteriaClients objectForKey:key] pointerValue];
        if (existing && OGHysteriaClientAlive(existing)) {
            OGHysteriaClientClose(client);
            OGHysteriaClientRelease(client);
            OGHysteriaClientRetain(existing);
            return existing;
        }
        if (existing) OGHysteriaClientRelease(existing);
        [VLHysteriaClients setObject:[NSValue valueWithPointer:client] forKey:key];
        OGHysteriaClientRetain(client);
        return client;
    }
}

- (OGTuicClient *)tuicClient {
    NSString *remembered = [[VLESSCertificateTrust shared] rememberedCertificateForConfig:_config];
    NSString *protocols = [_config.alpn componentsJoinedByString:@","] ?: @"";
    NSString *key = [NSString stringWithFormat:@"%lu|%@|%u|%@|%@|%@|%@|%@|%@|%d|%d|%@", OGCoreSocketNetworkGeneration(), _config.host, _config.port, _config.uuid, _config.password,
                     _config.sni, protocols, _config.udpRelayMode, _config.pinnedCertificate, (int)_config.allowInsecure, (int)_config.hidesServerName, remembered ?: @""];
    @synchronized ([VLESSSession class]) {
        if (!VLTuicClients) VLTuicClients = [[NSMutableDictionary alloc] init];
        for (NSString *known in [VLTuicClients allKeys]) {
            OGTuicClient *candidate = [[VLTuicClients objectForKey:known] pointerValue];
            if (OGTuicClientAlive(candidate)) continue;
            [VLTuicClients removeObjectForKey:known];
            OGTuicClientRelease(candidate);
        }
        OGTuicClient *client = [[VLTuicClients objectForKey:key] pointerValue];
        if (client) {
            OGTuicClientRetain(client);
            return client;
        }
    }
    if ([self isCancelled]) return NULL;
    OGTuicOptions options;
    memset(&options, 0, sizeof(options));
    const char *host = [_config.host UTF8String], *sni = [_config.sni UTF8String], *password = [_config.password UTF8String], *alpn = [protocols UTF8String];
    if (!host || strlen(host) >= sizeof(options.host) || !sni || strlen(sni) >= sizeof(options.serverName) ||
        !password || strlen(password) >= sizeof(options.password) || !alpn || strlen(alpn) >= sizeof(options.protocols) ||
        VLParseUUID([_config.uuid UTF8String], options.uuid) != VLESSOk) {
        [self setFailure:@"Неверные параметры сервера"];
        return NULL;
    }
    strcpy(options.host, host);
    strcpy(options.serverName, sni);
    strcpy(options.password, password);
    strcpy(options.protocols, alpn);
    options.port = _config.port;
    options.insecure = _config.allowInsecure;
    options.hideServerName = _config.hidesServerName;
    options.streamDatagrams = [_config.udpRelayMode isEqualToString:@"quic"];
    options.hasPin = _config.pinnedCertificate.length == 64 && VLDecodeHexBytes([_config.pinnedCertificate UTF8String], 64, options.pin, sizeof(options.pin));
    options.hasRememberedCertificate = remembered.length == 64 && VLDecodeHexBytes([remembered UTF8String], 64, options.rememberedCertificate, sizeof(options.rememberedCertificate));
    options.trustedCertificates = VLTrustedCertificateBundle();
    char message[256] = "";
    OGTuicCertificate certificate;
    memset(&certificate, 0, sizeof(certificate));
    OGTuicClient *client = OGTuicClientCreate(&options, &certificate, message, sizeof(message));
    if ([VLESSCertificateTrust appliesToConfig:_config] && certificate.observed) {
        NSString *observed = VLHexString(certificate.certificate, sizeof(certificate.certificate));
        if (client) [[VLESSCertificateTrust shared] acceptCertificate:observed forConfig:_config verified:YES];
        else if (certificate.changed) {
            [[VLESSCertificateTrust shared] recordChangedCertificate:observed forConfig:_config];
            VLSessionLog(@"[vless] %@: сертификат TUIC изменился", _config.name);
            [self setFailure:VLCertificateChangedFailure];
            return NULL;
        }
    }
    if (!client) {
        VLSessionLog(@"[vless] %@: TUIC не подключился: %@", _config.name, VLQUICFailure(message));
        [self setFailure:VLQUICFailure(message)];
        return NULL;
    }
    @synchronized ([VLESSSession class]) {
        OGTuicClient *existing = [[VLTuicClients objectForKey:key] pointerValue];
        if (existing && OGTuicClientAlive(existing)) {
            OGTuicClientClose(client);
            OGTuicClientRelease(client);
            OGTuicClientRetain(existing);
            return existing;
        }
        if (existing) OGTuicClientRelease(existing);
        [VLTuicClients setObject:[NSValue valueWithPointer:client] forKey:key];
        OGTuicClientRetain(client);
        return client;
    }
}

- (VLQUICClient)quicClient {
    VLQUICClient client = {NULL, NULL};
    if (_config.protocol == VLProtocolTUIC) client.tuic = [self tuicClient];
    else client.hysteria = [self hysteriaClient];
    return client;
}

- (VLProbeResult)probeQUICTelegramWithTimeout:(NSTimeInterval)timeout latencyMillis:(int *)latencyMillis {
    struct timeval start, now;
    gettimeofday(&start, NULL);
    VLQUICClient client = [self quicClient];
    if (!VLQUICClientIsOpen(client)) return VLProbeNoRoute;
    int pair[2];
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, pair) != 0) {
        VLQUICClientRelease(client);
        return VLProbeNoRoute;
    }
    OGCoreSocketPrepare(pair[1]);
    VLTelegramProbe probe;
    VLTelegramProbePrepare(&probe);
    VLQUICBridge bridge = VLQUICBridgeStart(client, pair[0], VLTelegramProbeHost, VLTelegramProbePort, probe.request, sizeof(probe.request));
    BOOL opened = VLQUICBridgeIsOpen(bridge);
    if (!opened) close(pair[0]);
    uint8_t response[64];
    size_t have = 0;
    VLTelegramAnswer answer = VLTelegramAnswerIncomplete;
    VLSetReceiveTimeout(pair[1], timeout);
    while (opened && answer == VLTelegramAnswerIncomplete && have < sizeof(response)) {
        ssize_t n = VLSocketReceive(pair[1], response + have, sizeof(response) - have);
        if (n <= 0) break;
        have += (size_t)n;
        answer = VLTelegramProbeAnswer(&probe, response, have);
    }
    close(pair[1]);
    if (bridge.tuic) OGTuicTCPCancel(bridge.tuic);
    if (bridge.hysteria) OGHysteriaTCPCancel(bridge.hysteria);
    VLQUICBridgeWait(bridge);
    char refusal[256] = "";
    BOOL refused = client.tuic && answer != VLTelegramAnswerValid && OGTuicClientFailure(client.tuic, refusal, sizeof(refusal));
    VLQUICClientRelease(client);
    if (refused) {
        VLSessionLog(@"[vless] %@: TUIC отключился: %@", _config.name, VLQUICFailure(refusal));
        [self setFailure:VLQUICFailure(refusal)];
        return VLProbeRejected;
    }
    if (!opened) {
        [self setFailure:@"Сервер не открыл соединение"];
        return VLProbeRejected;
    }
    if (answer != VLTelegramAnswerValid) {
        [self setFailure:VLTelegramAnswerFailure(answer, have)];
        return VLProbeRejected;
    }
    gettimeofday(&now, NULL);
    if (latencyMillis) *latencyMillis = (int)((now.tv_sec - start.tv_sec) * 1000 + (now.tv_usec - start.tv_usec) / 1000);
    return VLProbeOK;
}

- (BOOL)relayQUICClient:(int)clientFd host:(NSString *)host port:(uint16_t)port okReply:(NSData *)okReply initialData:(NSData *)initialData {
    VLQUICClient client = [self quicClient];
    if (!VLQUICClientIsOpen(client)) return NO;
    if (!VLSocketSendAll(clientFd, okReply.bytes, okReply.length)) {
        VLQUICClientRelease(client);
        close(clientFd);
        return YES;
    }
    uint8_t first[4096];
    const uint8_t *firstBytes = initialData.bytes;
    size_t firstLength = initialData.length;
    if (!firstLength) {
        VLSetReceiveTimeout(clientFd, 0.3);
        ssize_t n = VLSocketReceive(clientFd, first, sizeof(first));
        firstBytes = first;
        firstLength = n > 0 ? (size_t)n : 0;
        VLSetReceiveTimeout(clientFd, 0);
    }
    VLQUICBridge bridge = VLQUICBridgeStart(client, clientFd, host, port, firstBytes, firstLength);
    BOOL started = VLQUICBridgeIsOpen(bridge);
    if (!started || !VLQUICBridgeWait(bridge)) [self setFailure:[NSString stringWithFormat:@"%@: сервер не открыл соединение", [self protocolName]]];
    if (!started) close(clientFd);
    VLQUICClientRelease(client);
    return YES;
}

- (void)relayQUICAssociation:(int)controlFd {
    uint16_t localPort = 0;
    VLQUICClient client = [self quicClient];
    VLQUICDatagrams datagrams = VLQUICDatagramsOpen(client);
    int sessionFd = VLQUICDatagramsDescriptor(datagrams);
    int fd = sessionFd >= 0 ? OGCoreOpenSOCKSDatagramSocket(&localPort) : -1;
    uint8_t *scratch = fd >= 0 ? malloc(VLDatagramScratchCapacity) : NULL;
    BOOL ready = scratch && fd < FD_SETSIZE && sessionFd < FD_SETSIZE && controlFd < FD_SETSIZE;
    if (OGCoreSendSOCKSReply(controlFd, ready ? 0 : OGCoreSOCKSReplyGeneralFailure, localPort) && ready) {
        struct sockaddr_in clientAddress;
        BOOL hasClient = NO;
        memset(&clientAddress, 0, sizeof(clientAddress));
        while (![self isCancelled]) {
            fd_set readable;
            FD_ZERO(&readable);
            FD_SET(controlFd, &readable);
            FD_SET(fd, &readable);
            FD_SET(sessionFd, &readable);
            int maxFd = MAX(controlFd, MAX(fd, sessionFd));
            struct timeval wait = {1, 0};
            int count = select(maxFd + 1, &readable, NULL, NULL, &wait);
            if (count < 0) {
                if (errno == EINTR) continue;
                break;
            }
            if (FD_ISSET(controlFd, &readable)) {
                ssize_t n = recv(controlFd, scratch, 512, 0);
                if (n == 0 || (n < 0 && errno != EINTR && errno != EAGAIN && errno != EWOULDBLOCK)) break;
            }
            if (FD_ISSET(fd, &readable)) {
                for (int burst = 0; burst < 64; burst++) {
                    struct sockaddr_in sender;
                    socklen_t senderLength = sizeof(sender);
                    ssize_t n = recvfrom(fd, scratch, VLDatagramScratchCapacity, 0, (struct sockaddr *)&sender, &senderLength);
                    if (n < 0) break;
                    if (senderLength < sizeof(sender) || sender.sin_family != AF_INET || sender.sin_addr.s_addr != htonl(INADDR_LOOPBACK)) continue;
                    if (!hasClient) {
                        clientAddress = sender;
                        hasClient = YES;
                    } else if (clientAddress.sin_port != sender.sin_port) {
                        continue;
                    }
                    OGCoreSOCKSRequest destination;
                    size_t offset = OGCoreParseSOCKSDatagram(scratch, (size_t)n, &destination);
                    if (offset) VLQUICDatagramsSend(datagrams, destination.host, destination.port, scratch + offset, (size_t)n - offset);
                }
            }
            if (FD_ISSET(sessionFd, &readable)) {
                ssize_t n = recv(sessionFd, scratch, VLDatagramScratchCapacity, 0);
                if (n <= 0 && !VLQUICClientAlive(client)) break;
                if (n > 0 && hasClient) sendto(fd, scratch, (size_t)n, 0, (const struct sockaddr *)&clientAddress, sizeof(clientAddress));
            }
        }
    }
    free(scratch);
    if (fd >= 0) close(fd);
    VLQUICDatagramsClose(datagrams);
    VLQUICClientRelease(client);
    close(controlFd);
}

- (VLProbeResult)probeTelegramWithTimeout:(NSTimeInterval)timeout
                            latencyMillis:(int *)latencyMillis {
    [self setFailure:nil];
    _staleResumption = NO;
    VLProbeResult result = [self runTelegramProbeWithTimeout:timeout latencyMillis:latencyMillis];
    if (result != VLProbeOK && _staleResumption) {
        [self setFailure:nil];
        result = [self runTelegramProbeWithTimeout:timeout latencyMillis:latencyMillis];
    }
    if (result != VLProbeOK && !_lastFailure)
        [self setFailure:result == VLProbeNoRoute ? @"Нет соединения с сервером"
                       : result == VLProbeTLSFailed ? @"Не удалось установить защищённое соединение"
                       : result == VLProbeUnsupported ? @"Не поддерживается"
                       : @"Сервер не пропустил запрос"];
    return result;
}

- (VLProbeResult)runTelegramProbeWithTimeout:(NSTimeInterval)timeout
                               latencyMillis:(int *)latencyMillis {
    if (![_config isSupported]) return VLProbeUnsupported;

    struct timeval start, now;
    gettimeofday(&start, NULL);
    if (_config.protocol == VLProtocolHysteria2 || _config.protocol == VLProtocolTUIC) return [self probeQUICTelegramWithTimeout:timeout latencyMillis:latencyMillis];
    if (_config.protocol == VLProtocolWireGuard) {
        if ([self isCancelled]) return VLProbeNoRoute;
        AWGTunnel *tunnel = [[AWGTunnel alloc] initWithConfig:[_config wireGuardConfig]];
        tunnel.startsSOCKSListener = NO;
        NSError *error = nil;
        BOOL started = [tunnel startWithError:&error cancelled:^BOOL{ return [self isCancelled]; }];
        [tunnel stop];
        [tunnel release];
        gettimeofday(&now, NULL);
        if (started && latencyMillis) *latencyMillis = (int)((now.tv_sec - start.tv_sec) * 1000 + (now.tv_usec - start.tv_usec) / 1000);
        if (!started) {
            VLSessionLog(@"[vless] %@: WireGuard не ответил: %@", _config.name, [error localizedDescription]);
            [self setFailure:[NSString stringWithFormat:@"WireGuard: %@", [error localizedDescription] ?: @"нет ответа"]];
        }
        return started ? VLProbeOK : VLProbeNoRoute;
    }

    VLLink link;
    VLProbeResult failure = VLProbeNoRoute;
    if (![self openLink:&link timeout:timeout vision:YES shared:NO failure:&failure]) return failure;

    VLTelegramProbe probe;
    VLTelegramProbePrepare(&probe);
    if (![self sendHeaderOn:&link host:VLTelegramProbeHost port:VLTelegramProbePort command:VLCmdTCP
                    payload:probe.request length:sizeof(probe.request)]) {
        if (link.upgradeStatus && link.upgradeStatus != 101) [self setUpgradeFailure:&link];
        else if (!_lastFailure) [self setFailure:[NSString stringWithFormat:@"%@: не удалось отправить запрос", [self protocolName]]];
        [self noteFailureOfLink:&link];
        VLLinkClose(&link);
        return VLProbeRejected;
    }

    VLSetReceiveTimeout(link.fd, timeout);

    uint8_t buffer[4096];
    size_t have = 0;
    BOOL headerParsed = NO;
    VLTelegramAnswer answer = VLTelegramAnswerIncomplete;
    NSTimeInterval deadline = [NSDate timeIntervalSinceReferenceDate] + timeout;
    while (answer == VLTelegramAnswerIncomplete && [NSDate timeIntervalSinceReferenceDate] < deadline) {
        if (have >= sizeof(buffer)) break;
        ssize_t n = VLLinkRead(&link, buffer + have, sizeof(buffer) - have);
        if (n == VL_AGAIN) continue;
        if (n <= 0) break;
        have += (size_t)n;
        if (!headerParsed && link.responseless) {
            headerParsed = YES;
        } else if (!headerParsed) {
            size_t headerLength = 0;
            VLESSStatus parsed = VLParseResponse(buffer, have, &headerLength);
            if (parsed == VLESSNeedMoreData) continue;
            if (parsed != VLESSOk) {
                [self setFailure:@"VLESS: сервер ответил не по протоколу"];
                VLLinkClose(&link);
                return VLProbeRejected;
            }
            headerParsed = YES;

            memmove(buffer, buffer + headerLength, have - headerLength);
            have -= headerLength;
            ssize_t kept = VLLinkAfterVLESSHeader(&link, buffer, have);
            if (kept < 0) { VLLinkClose(&link); return VLProbeRejected; }
            have = (size_t)kept;
        }
        answer = VLTelegramProbeAnswer(&probe, buffer, have);
    }
    [self noteClosingLink:&link];
    if (answer != VLTelegramAnswerValid) [self noteFailureOfLink:&link];
    VLLinkClose(&link);
    if (answer != VLTelegramAnswerValid) {
        if ([self isCancelled] || _lastFailure) return VLProbeRejected;
        NSMutableString *dump = [NSMutableString string];
        for (size_t i = 0; i < have && i < 24; i++) [dump appendFormat:@"%02x ", buffer[i]];
        VLSessionLog(@"[vless] %@: заголовок %@, данных от Telegram %lu (%@)", _config.name,
             headerParsed ? @"принят" : @"не разобран", (unsigned long)have, dump);
        if (link.upgradeStatus && link.upgradeStatus != 101) [self setUpgradeFailure:&link];
        else if (headerParsed) [self setFailure:VLTelegramAnswerFailure(answer, have)];
        else if (have) [self setFailure:[NSString stringWithFormat:@"%@: сервер ответил не по протоколу", [self protocolName]]];
        else [self setFailure:[NSString stringWithFormat:@"%@: нет ответа от Telegram через сервер — выход сервера не пускает к Telegram или неверный %@",
                               [self protocolName], _config.protocol == VLProtocolVLESS || _config.protocol == VLProtocolVMess ? @"UUID" : @"пароль"]];
        return VLProbeRejected;
    }

    gettimeofday(&now, NULL);
    if (latencyMillis) {
        *latencyMillis = (int)((now.tv_sec - start.tv_sec) * 1000 +
                               (now.tv_usec - start.tv_usec) / 1000);
    }
    return VLProbeOK;
}

- (void)relayClient:(int)clientFd overLink:(VLLink *)link forwarded:(BOOL *)forwarded delivered:(BOOL *)delivered {
    VLTransportStartRelay(link->transport);
    BOOL headerSkipped = link->responseless;
    NSMutableData *responseHeader = [NSMutableData data];
    uint8_t buffer[16384];
    VLHeldBytes held = {NULL, 0, 0};
    BOOL clientEnded = NO;
    int clientFlags = fcntl(clientFd, F_GETFL, 0);
    if (clientFlags >= 0) fcntl(clientFd, F_SETFL, clientFlags | O_NONBLOCK);
    for (;;) {
        fd_set r, w;
        BOOL blocked = held.end > held.start;
        BOOL pending = !blocked && VLLinkHasPending(link);
        if (clientEnded && !blocked && !pending) break;
        FD_ZERO(&r);
        FD_ZERO(&w);
        if (!clientEnded) FD_SET(clientFd, &r);
        if (blocked) FD_SET(clientFd, &w);
        else FD_SET(link->fd, &r);
        int maxFd = clientFd > link->fd ? clientFd : link->fd;
        int timer = blocked ? 1000 : VLLinkTimerMillis(link);
        if (timer == 0 && (link->transport || link->any)) {
            if (!VLLinkTickCarrier(link)) break;
            timer = VLLinkTimerMillis(link);
        }
        if (pending) timer = 0;
        struct timeval wait = { timer > 0 ? timer / 1000 : 0, timer > 0 ? (timer % 1000) * 1000 : 0 };
        int ready = select(maxFd + 1, &r, &w, NULL, timer >= 0 ? &wait : NULL);
        if (ready < 0) { if (errno == EINTR) continue; break; }
        if (ready == 0 && !pending) {
            if (blocked ? [self isCancelled] : !VLLinkTick(link)) break;
            continue;
        }
        if (pending) FD_SET(link->fd, &r);

        if (!clientEnded && FD_ISSET(clientFd, &r)) {
            ssize_t n = VLSocketReceive(clientFd, buffer, sizeof(buffer));
            if (n > 0) {
                if (!VLLinkWrite(link, buffer, (size_t)n)) break;
                *forwarded = YES;
            } else if (n == 0 && (pending || blocked)) clientEnded = YES;
            else if (n == 0 || (errno != EAGAIN && errno != EWOULDBLOCK)) break;
        }
        if (blocked) {
            if (FD_ISSET(clientFd, &w) && !VLHeldBytesSend(&held, clientFd)) break;
            continue;
        }
        if (FD_ISSET(link->fd, &r)) {
            ssize_t n = VLLinkRead(link, buffer, sizeof(buffer));
            if (n == VL_AGAIN) continue;
            if (n <= 0) break;
            const uint8_t *out = buffer;
            size_t outLength = (size_t)n;
            if (!headerSkipped) {
                [responseHeader appendBytes:buffer length:outLength];
                size_t headerLength = 0;
                VLESSStatus parsed = VLParseResponse(responseHeader.bytes, responseHeader.length, &headerLength);
                if (parsed == VLESSNeedMoreData) continue;
                if (parsed != VLESSOk) break;
                headerSkipped = YES;
                out = (const uint8_t *)responseHeader.mutableBytes + headerLength;
                outLength = responseHeader.length - headerLength;
                ssize_t kept = VLLinkAfterVLESSHeader(link, (uint8_t *)out, outLength);
                if (kept < 0) break;
                outLength = (size_t)kept;
                if (!outLength) continue;
            }
            if (!VLHeldBytesOffer(&held, clientFd, out, outLength)) break;
            *delivered = YES;
        }
    }
    free(held.data);
}

- (BOOL)relayClient:(int)clientFd host:(NSString *)host port:(uint16_t)port
            okReply:(NSData *)okReply initialData:(NSData *)initialData {
    if (![_config isSupported] || _config.protocol == VLProtocolWireGuard || clientFd < 0 || clientFd >= FD_SETSIZE) return NO;
    if (_config.protocol == VLProtocolHysteria2 || _config.protocol == VLProtocolTUIC)
        return [self relayQUICClient:clientFd host:host port:port okReply:okReply initialData:initialData];
    VLLink link;
    VLProbeResult failure;
    if (![self openLink:&link timeout:10.0 vision:YES shared:YES failure:&failure]) return NO;

    if (!VLSocketSendAll(clientFd, okReply.bytes, okReply.length)) {
        VLLinkClose(&link);
        close(clientFd);
        return YES;
    }

    uint8_t first[4096];
    const uint8_t *firstBytes = first;
    size_t firstLength = 0;
    if (initialData.length) {
        firstBytes = initialData.bytes;
        firstLength = initialData.length;
    } else {
        VLSetReceiveTimeout(clientFd, 5.0);
        ssize_t n = VLSocketReceive(clientFd, first, sizeof(first));
        firstLength = n > 0 ? (size_t)n : 0;
        VLSetReceiveTimeout(clientFd, 0);
    }

    for (int attempt = 0;; attempt++) {
        BOOL forwarded = NO, delivered = NO;
        BOOL sent = [self sendHeaderOn:&link host:host port:port command:VLCmdTCP payload:firstBytes length:firstLength];
        if (sent) [self relayClient:clientFd overLink:&link forwarded:&forwarded delivered:&delivered];
        else if (!link.any) break;
        if (attempt || forwarded || delivered || !VLLinkStale(&link)) {
            [self noteFailureOfLink:&link];
            if (!delivered && !_lastFailure) [self setFailure:[NSString stringWithFormat:@"%@: соединение закрыто без ответа", [self protocolName]]];
            break;
        }
        VLLinkClose(&link);
        if (![self openLink:&link timeout:10.0 vision:YES shared:YES failure:&failure]) {
            close(clientFd);
            return YES;
        }
    }
    VLLinkClose(&link);
    close(clientFd);
    return YES;
}

- (BOOL)usesDatagramSocket {
    return (_config.protocol == VLProtocolShadowsocks && !_config.udpOverTCP) || _config.protocol == VLProtocolSOCKS;
}

- (BOOL)openDatagramSocketForFlow:(VLDatagramFlow *)flow {
    char relayHost[256];
    uint16_t relayPort = _config.port;
    const char *serverHost = [_config.host UTF8String];
    if (!serverHost || strlen(serverHost) >= sizeof(relayHost)) return NO;
    memcpy(relayHost, serverHost, strlen(serverHost) + 1);
    memset(&flow->link, 0, sizeof(flow->link));
    flow->link.fd = -1;
    if (_config.protocol == VLProtocolShadowsocks) {
        OGProxyCodecOptions options;
        flow->packetSession = [_config fillCodecOptions:&options] ? OGShadowsocksPacketSessionCreate(&options) : NULL;
        if (!flow->packetSession) return NO;
    }
    if (_config.protocol == VLProtocolSOCKS) {
        VLProbeResult failure = VLProbeNoRoute;
        char boundHost[64];
        uint16_t boundPort = 0;
        if (![self openLink:&flow->link timeout:10.0 vision:NO shared:NO failure:&failure]) return NO;
        OGCoreStream stream;
        VLStreamForLink(&flow->link, &stream, NO);
        if (!OGProxySOCKSConnect(&stream, [_config.username UTF8String] ?: "", [_config.password UTF8String] ?: "", 1,
                                 "0.0.0.0", 0, boundHost, sizeof(boundHost), &boundPort) || !boundPort) {
            VLLinkClose(&flow->link);
            return NO;
        }
        if (strcmp(boundHost, "0.0.0.0") != 0 && strcmp(boundHost, "::") != 0) memcpy(relayHost, boundHost, strlen(boundHost) + 1);
        relayPort = boundPort;
        flow->link.responseless = YES;
    }
    OGCoreSocketAddress addresses[OGCoreSocketAddressLimit];
    int addressCount = OGCoreSocketResolve(relayHost, relayPort, 5.0, addresses, OGCoreSocketAddressLimit, NULL);
    flow->socket = -1;
    OGCoreSocketOrderAddresses(addresses, addressCount, OGCoreSocketPreferredFamily(relayHost) ?: AF_INET);
    for (int i = 0; i < addressCount && flow->socket < 0; i++) {
        int fd = socket(addresses[i].storage.ss_family, SOCK_DGRAM, IPPROTO_UDP);
        if (fd < 0) continue;
        int flags = fcntl(fd, F_GETFL, 0);
        if (fd >= FD_SETSIZE || OGCoreSocketPrepare(fd) < 0 || flags < 0 || fcntl(fd, F_SETFL, flags | O_NONBLOCK) < 0 ||
            connect(fd, (struct sockaddr *)&addresses[i].storage, addresses[i].length) != 0) {
            close(fd);
            continue;
        }
        flow->socket = fd;
    }
    if (flow->socket < 0) {
        VLLinkClose(&flow->link);
        OGShadowsocksPacketSessionDestroy(flow->packetSession);
        flow->packetSession = NULL;
    }
    return flow->socket >= 0;
}

- (VLDatagramFlow *)datagramFlowFor:(const OGCoreSOCKSRequest *)destination flows:(VLDatagramFlow *)flows retryAt:(NSTimeInterval *)retryAt {
    BOOL cone = ![self usesDatagramSocket] && [_config carriesConeDatagramsToPort:destination->port];
    VLDatagramFlow *available = NULL, *leastUsed = NULL;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    for (NSUInteger i = 0; i < VLDatagramFlowLimit; i++) {
        VLDatagramFlow *flow = &flows[i];
        if (flow->open && flow->cone == cone && (cone || (flow->port == destination->port && strcmp(flow->host, destination->host) == 0))) {
            flow->usedAt = now;
            return flow;
        }
        if (!flow->open && !available) available = flow;
        if (flow->open && (!leastUsed || flow->usedAt < leastUsed->usedAt)) leastUsed = flow;
    }
    if (now < *retryAt) return NULL;
    if (!available && leastUsed && now - leastUsed->usedAt >= VLDatagramFlowIdleLimit) {
        [self closeDatagramFlow:leastUsed];
        available = leastUsed;
    }
    if (!available) return NULL;
    if (!available->buffer) available->buffer = malloc(VLDatagramFlowCapacity);
    if (!available->buffer) return NULL;
    VLProbeResult failure = VLProbeNoRoute;
    available->socket = -1;
    BOOL opened = [self usesDatagramSocket] ? [self openDatagramSocketForFlow:available]
                                            : [self openLink:&available->link timeout:10.0 vision:cone shared:YES failure:&failure];
    if (!opened) {
        VLSessionLog(@"[vless] UDP через %@ не открылся: %d", _config.name, (int)failure);
        *retryAt = [NSDate timeIntervalSinceReferenceDate] + 2.0;
        return NULL;
    }
    memcpy(available->host, destination->host, sizeof(available->host));
    available->port = destination->port;
    available->open = YES;
    available->cone = cone;
    available->headerSent = NO;
    available->headerSkipped = NO;
    available->fresh = YES;
    available->usedAt = available->heartbeatAt = [NSDate timeIntervalSinceReferenceDate];
    available->buffered = 0;
    return available;
}

- (BOOL)sendConeDatagram:(const uint8_t *)payload length:(size_t)length to:(const OGCoreSOCKSRequest *)destination
                identity:(const uint8_t *)identity flow:(VLDatagramFlow *)flow {
    VLDestination target;
    if (VLDestinationFromHost(destination->host, destination->port, &target) != VLESSOk) return NO;
    if (!length || length > VLXUDPPayloadLimit) return YES;
    uint8_t frame[VLXUDPFrameOverhead + VLXUDPPayloadLimit];
    size_t framed = VLXUDPWriteFrame(&target, flow->headerSent ? NULL : identity, payload, length, frame, sizeof(frame));
    if (!framed) return NO;
    if (flow->headerSent) return VLLinkWrite(&flow->link, frame, framed);
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    BOOL sent = [self sendHeaderOn:&flow->link host:[NSString stringWithUTF8String:VLXUDPHost] port:VLXUDPPort command:VLCmdMux
                           payload:frame length:framed];
    [pool drain];
    flow->headerSent = sent;
    return sent;
}

- (BOOL)sendDatagram:(const uint8_t *)payload length:(size_t)length to:(const OGCoreSOCKSRequest *)destination
            identity:(const uint8_t *)identity flow:(VLDatagramFlow *)flow {
    if (flow->cone) return [self sendConeDatagram:payload length:length to:destination identity:identity flow:flow];
    if (flow->socket >= 0) {
        OGProxyBuffer packet = {0};
        BOOL sealed;
        if (flow->packetSession) {
            sealed = OGShadowsocksPacketSeal(flow->packetSession, flow->host, flow->port, payload, length, &packet);
        } else {
            uint8_t header[300] = {0, 0, 0};
            size_t address = OGProxyWriteAddress(header + 3, sizeof(header) - 3, flow->host, flow->port, 0, 1, 3, 4);
            sealed = address && OGProxyBufferAppend(&packet, header, 3 + address) && OGProxyBufferAppend(&packet, payload, length);
        }
        BOOL sent = sealed && send(flow->socket, packet.data, packet.length, 0) >= 0;
        if (!sent && sealed && (errno == EAGAIN || errno == EWOULDBLOCK || errno == ENOBUFS || errno == ECONNREFUSED)) sent = YES;
        OGProxyBufferFree(&packet);
        return sent;
    }
    uint8_t *framed = malloc(length + 2);
    if (!framed) return NO;
    framed[0] = (uint8_t)(length >> 8);
    framed[1] = (uint8_t)length;
    if (length) memcpy(framed + 2, payload, length);
    BOOL sent;
    if (!flow->headerSent) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        NSString *host = [NSString stringWithUTF8String:flow->host];
        sent = host && [self sendHeaderOn:&flow->link host:host port:flow->port command:VLCmdUDP payload:framed length:length + 2];
        [pool drain];
        flow->headerSent = sent;
    } else {
        sent = VLLinkWrite(&flow->link, framed, length + 2);
    }
    free(framed);
    return sent;
}

- (BOOL)receiveSocketDatagramsForFlow:(VLDatagramFlow *)flow socket:(int)fd client:(const struct sockaddr_in *)client scratch:(uint8_t *)scratch {
    size_t headerSize = OGCoreWriteSOCKSDatagramHeader(scratch, 262, flow->host, flow->port);
    if (!headerSize) return NO;
    for (int burst = 0; burst < 64; burst++) {
        ssize_t n = recv(flow->socket, flow->buffer, VLDatagramFlowCapacity, 0);
        if (n < 0) return errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR || errno == ECONNREFUSED;
        const uint8_t *payload = NULL;
        size_t length = 0;
        OGProxyBuffer opened = {0};
        if (flow->packetSession) {
            if (OGShadowsocksPacketOpen(flow->packetSession, flow->buffer, (size_t)n, &opened)) {
                payload = opened.data;
                length = opened.length;
            }
        } else {
            OGCoreSOCKSRequest source;
            size_t offset = OGCoreParseSOCKSDatagram(flow->buffer, (size_t)n, &source);
            if (offset) {
                payload = flow->buffer + offset;
                length = (size_t)n - offset;
            }
        }
        if (payload && headerSize + length <= VLDatagramScratchCapacity) {
            memcpy(scratch + headerSize, payload, length);
            sendto(fd, scratch, headerSize + length, 0, (const struct sockaddr *)client, sizeof(*client));
        }
        OGProxyBufferFree(&opened);
    }
    return YES;
}

- (BOOL)receiveDatagramsForFlow:(VLDatagramFlow *)flow socket:(int)fd client:(const struct sockaddr_in *)client scratch:(uint8_t *)scratch {
    if (flow->socket >= 0) return [self receiveSocketDatagramsForFlow:flow socket:fd client:client scratch:scratch];
    ssize_t n = VLLinkRead(&flow->link, flow->buffer + flow->buffered, VLDatagramFlowCapacity - flow->buffered);
    if (n == VL_AGAIN) return YES;
    if (n <= 0) return NO;
    flow->buffered += (size_t)n;
    size_t offset = 0;
    if (!flow->headerSkipped && !flow->link.responseless) {
        size_t headerLength = 0;
        VLESSStatus parsed = VLParseResponse(flow->buffer, flow->buffered, &headerLength);
        if (parsed == VLESSNeedMoreData) return YES;
        if (parsed != VLESSOk) return NO;
        flow->headerSkipped = YES;
        offset = headerLength;
        ssize_t kept = VLLinkAfterVLESSHeader(&flow->link, flow->buffer + offset, flow->buffered - offset);
        if (kept < 0) return NO;
        flow->buffered = offset + (size_t)kept;
    }
    if (flow->cone) return [self deliverConeDatagramsForFlow:flow from:offset socket:fd client:client scratch:scratch];
    size_t headerSize = OGCoreWriteSOCKSDatagramHeader(scratch, 262, flow->host, flow->port);
    if (!headerSize) return NO;
    while (flow->buffered - offset >= 2) {
        size_t length = ((size_t)flow->buffer[offset] << 8) | flow->buffer[offset + 1];
        if (flow->buffered - offset - 2 < length) break;
        memcpy(scratch + headerSize, flow->buffer + offset + 2, length);
        sendto(fd, scratch, headerSize + length, 0, (const struct sockaddr *)client, sizeof(*client));
        offset += 2 + length;
    }
    if (offset) {
        memmove(flow->buffer, flow->buffer + offset, flow->buffered - offset);
        flow->buffered -= offset;
    }
    return YES;
}

- (BOOL)deliverConeDatagramsForFlow:(VLDatagramFlow *)flow from:(size_t)offset socket:(int)fd
                             client:(const struct sockaddr_in *)client scratch:(uint8_t *)scratch {
    for (;;) {
        size_t consumed = 0, length = 0;
        VLDestination source;
        int sourced = 0;
        const uint8_t *payload = NULL;
        VLESSStatus parsed = VLXUDPReadFrame(flow->buffer + offset, flow->buffered - offset, &consumed, &source, &sourced, &payload, &length);
        if (parsed == VLESSNeedMoreData) break;
        if (parsed != VLESSOk) return NO;
        offset += consumed;
        if (!payload) continue;
        char host[256];
        uint16_t port = flow->port;
        if (sourced && VLDestinationText(&source, host, sizeof(host))) port = source.port;
        else memcpy(host, flow->host, sizeof(host));
        size_t headerSize = OGCoreWriteSOCKSDatagramHeader(scratch, 262, host, port);
        if (!headerSize || headerSize + length > VLDatagramScratchCapacity) continue;
        memcpy(scratch + headerSize, payload, length);
        sendto(fd, scratch, headerSize + length, 0, (const struct sockaddr *)client, sizeof(*client));
    }
    if (offset) {
        memmove(flow->buffer, flow->buffer + offset, flow->buffered - offset);
        flow->buffered -= offset;
    }
    return flow->buffered < VLDatagramFlowCapacity;
}

- (void)closeDatagramFlow:(VLDatagramFlow *)flow {
    if (!flow->open) return;
    VLLinkClose(&flow->link);
    if (flow->socket >= 0) close(flow->socket);
    flow->socket = -1;
    OGShadowsocksPacketSessionDestroy(flow->packetSession);
    flow->packetSession = NULL;
    flow->open = NO;
    flow->buffered = 0;
}

- (void)relayUDPAssociation:(int)controlFd {
    if ((_config.protocol == VLProtocolHysteria2 || _config.protocol == VLProtocolTUIC) && [_config isSupported]) {
        [self relayQUICAssociation:controlFd];
        return;
    }
    uint16_t localPort = 0;
    int fd = [_config isSupported] && [_config supportsDatagrams] && _config.protocol != VLProtocolWireGuard ? OGCoreOpenSOCKSDatagramSocket(&localPort) : -1;
    if (fd >= FD_SETSIZE) {
        close(fd);
        fd = -1;
    }
    VLDatagramFlow *flows = fd >= 0 ? calloc(VLDatagramFlowLimit, sizeof(VLDatagramFlow)) : NULL;
    uint8_t *scratch = flows ? malloc(VLDatagramScratchCapacity) : NULL;
    BOOL ready = scratch && controlFd < FD_SETSIZE;
    if (OGCoreSendSOCKSReply(controlFd, ready ? 0 : OGCoreSOCKSReplyGeneralFailure, localPort) && ready) {
        VLSessionLog(@"[vless] SOCKS5 UDP association on 127.0.0.1:%u через %@", localPort, _config.name);
        struct sockaddr_in client;
        memset(&client, 0, sizeof(client));
        BOOL hasClient = NO;
        NSTimeInterval retryAt = 0;
        uint8_t identity[VLXUDPIdentityLength];
        if (RAND_bytes(identity, sizeof(identity)) != 1) memset(identity, 0, sizeof(identity));
        while (![self isCancelled]) {
            fd_set readable;
            FD_ZERO(&readable);
            FD_SET(controlFd, &readable);
            FD_SET(fd, &readable);
            int maxFd = controlFd > fd ? controlFd : fd;
            BOOL pending = NO;
            for (NSUInteger i = 0; i < VLDatagramFlowLimit; i++) {
                if (!flows[i].open) continue;
                if (flows[i].socket >= 0) {
                    FD_SET(flows[i].socket, &readable);
                    if (flows[i].socket > maxFd) maxFd = flows[i].socket;
                }
                if (flows[i].link.fd < 0) continue;
                FD_SET(flows[i].link.fd, &readable);
                if (flows[i].link.fd > maxFd) maxFd = flows[i].link.fd;
                if (VLLinkHasPending(&flows[i].link)) pending = YES;
            }
            int timer = pending ? 0 : 1000;
            for (NSUInteger i = 0; i < VLDatagramFlowLimit; i++) {
                if (!flows[i].open || flows[i].link.fd < 0) continue;
                int flowTimer = VLLinkTimerMillis(&flows[i].link);
                if (flowTimer >= 0 && flowTimer < timer) timer = flowTimer;
            }
            struct timeval wait = {timer / 1000, (timer % 1000) * 1000};
            int count = select(maxFd + 1, &readable, NULL, NULL, &wait);
            if (count < 0) {
                if (errno == EINTR) continue;
                break;
            }
            NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
            for (NSUInteger i = 0; i < VLDatagramFlowLimit; i++) {
                if (!flows[i].open || flows[i].link.fd < 0) continue;
                if (!VLDatagramFlowTick(&flows[i], now)) [self closeDatagramFlow:&flows[i]];
            }
            if (FD_ISSET(controlFd, &readable)) {
                ssize_t n = recv(controlFd, scratch, 512, 0);
                if (n == 0 || (n < 0 && errno != EINTR && errno != EAGAIN && errno != EWOULDBLOCK)) break;
            }
            if (FD_ISSET(fd, &readable)) {
                for (int burst = 0; burst < 64; burst++) {
                    struct sockaddr_in sender;
                    socklen_t senderLength = sizeof(sender);
                    ssize_t n = recvfrom(fd, scratch, VLDatagramScratchCapacity, 0, (struct sockaddr *)&sender, &senderLength);
                    if (n < 0) break;
                    if (senderLength < sizeof(sender) || sender.sin_family != AF_INET || sender.sin_addr.s_addr != htonl(INADDR_LOOPBACK)) continue;
                    if (!hasClient) {
                        client = sender;
                        hasClient = YES;
                    } else if (client.sin_port != sender.sin_port) {
                        continue;
                    }
                    OGCoreSOCKSRequest destination;
                    size_t offset = OGCoreParseSOCKSDatagram(scratch, (size_t)n, &destination);
                    if (!offset || (size_t)n - offset > 65535) continue;
                    VLDatagramFlow *flow = [self datagramFlowFor:&destination flows:flows retryAt:&retryAt];
                    if (flow && ![self sendDatagram:scratch + offset length:(size_t)n - offset to:&destination identity:identity flow:flow])
                        [self closeDatagramFlow:flow];
                }
            }
            for (NSUInteger i = 0; i < VLDatagramFlowLimit; i++) {
                VLDatagramFlow *flow = &flows[i];
                if (!flow->open) continue;
                if (flow->fresh) {
                    flow->fresh = NO;
                    continue;
                }
                if (flow->socket >= 0) {
                    if (flow->link.fd >= 0 && FD_ISSET(flow->link.fd, &readable)) {
                        ssize_t n = VLLinkReadStream(&flow->link, scratch, 512);
                        if (n == 0 || (n < 0 && n != VL_AGAIN && errno != EINTR && errno != EAGAIN && errno != EWOULDBLOCK)) {
                            [self closeDatagramFlow:flow];
                            continue;
                        }
                    }
                    if (!FD_ISSET(flow->socket, &readable)) continue;
                } else if (!FD_ISSET(flow->link.fd, &readable) && !VLLinkHasPending(&flow->link)) {
                    continue;
                }
                flow->usedAt = now;
                if (!hasClient || ![self receiveDatagramsForFlow:flow socket:fd client:&client scratch:scratch]) [self closeDatagramFlow:flow];
            }
        }
    }
    if (flows) {
        for (NSUInteger i = 0; i < VLDatagramFlowLimit; i++) {
            [self closeDatagramFlow:&flows[i]];
            free(flows[i].buffer);
        }
        free(flows);
    }
    free(scratch);
    if (fd >= 0) close(fd);
    close(controlFd);
}

@end
