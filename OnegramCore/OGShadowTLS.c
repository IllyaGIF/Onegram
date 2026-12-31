#include "OGShadowTLS.h"
#include "OGCoreSocket.h"
#include "OGCoreStream.h"
#include "OGCoreSupport.h"

#include <errno.h>
#include <fcntl.h>
#include <openssl/crypto.h>
#include <openssl/evp.h>
#include <openssl/hmac.h>
#include <openssl/rand.h>
#include <poll.h>
#include <pthread.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

enum {
    OGShadowTLSHandshakeRecord = 22,
    OGShadowTLSDataRecord = 23,
    OGShadowTLSServerHello = 2,
    OGShadowTLSModernVersion = 0x0304,
    OGShadowTLSHeaderLength = 5,
    OGShadowTLSTagLength = 4,
    OGShadowTLSSessionLength = 32,
    OGShadowTLSRandomOffset = 11,
    OGShadowTLSRandomLength = 32,
    OGShadowTLSBodyLimit = 16384 + 2048 + 4,
    OGShadowTLSInputCapacity = 2 * (OGShadowTLSBodyLimit + 5),
    OGShadowTLSPayloadLimit = 16384 - 4,
    OGShadowTLSBridgeBuffer = 128 * 1024
};

struct OGShadowTLS {
    int fd;
    char *password;
    uint8_t serverRandom[OGShadowTLSRandomLength];
    uint8_t mask[32];
    int greeted;
    int confirmed;
    int refused;
    HMAC_CTX *handshake;
    HMAC_CTX *incoming;
    HMAC_CTX *outgoing;
    HMAC_CTX *scratch;
    HMAC_CTX *outgoingScratch;
    pthread_mutex_t outgoingLock;
    uint8_t input[OGShadowTLSInputCapacity];
    size_t inputStart;
    size_t inputEnd;
    size_t plainStart;
    size_t plainEnd;
    int closed;
    int failed;
    int writeFailed;
};

static size_t OGShadowTLSRead16(const uint8_t *bytes)
{
    return ((size_t)bytes[0] << 8) | bytes[1];
}

static HMAC_CTX *OGShadowTLSDigest(const char *password, const uint8_t *random, const char *side)
{
    HMAC_CTX *context = HMAC_CTX_new();
    if (context && HMAC_Init_ex(context, password, (int)strlen(password), EVP_sha1(), NULL) == 1 &&
        (!random || HMAC_Update(context, random, OGShadowTLSRandomLength) == 1) &&
        (!side || HMAC_Update(context, (const uint8_t *)side, 1) == 1)) return context;
    HMAC_CTX_free(context);
    return NULL;
}

static int OGShadowTLSTag(HMAC_CTX *context, HMAC_CTX *scratch, const uint8_t *bytes, size_t length, uint8_t tag[OGShadowTLSTagLength])
{
    uint8_t digest[EVP_MAX_MD_SIZE];
    unsigned digestLength = 0;
    if (HMAC_Update(context, bytes, length) != 1 || HMAC_CTX_copy(scratch, context) != 1 ||
        HMAC_Final(scratch, digest, &digestLength) != 1 || digestLength < OGShadowTLSTagLength) return 0;
    memcpy(tag, digest, OGShadowTLSTagLength);
    return 1;
}

static int OGShadowTLSSignHello(void *context, uint8_t *hello, size_t length, size_t sessionOffset)
{
    OGShadowTLS *shadow = context;
    uint8_t *signature = hello + sessionOffset + OGShadowTLSSessionLength - OGShadowTLSTagLength;
    uint8_t tag[OGShadowTLSTagLength];
    HMAC_CTX *digest = OGShadowTLSDigest(shadow->password, NULL, NULL);
    int signedHello;
    if (!digest) return 0;
    memset(signature, 0, OGShadowTLSTagLength);
    signedHello = RAND_bytes(hello + sessionOffset, OGShadowTLSSessionLength - OGShadowTLSTagLength) == 1 &&
        OGShadowTLSTag(digest, shadow->scratch, hello, length, tag);
    if (signedHello) memcpy(signature, tag, sizeof(tag));
    HMAC_CTX_free(digest);
    return signedHello;
}

static int OGShadowTLSGreet(OGShadowTLS *shadow, const uint8_t *random)
{
    EVP_MD_CTX *context = EVP_MD_CTX_new();
    unsigned length = 0;
    int ready;
    memcpy(shadow->serverRandom, random, sizeof(shadow->serverRandom));
    shadow->handshake = OGShadowTLSDigest(shadow->password, random, NULL);
    shadow->incoming = OGShadowTLSDigest(shadow->password, random, "S");
    shadow->outgoing = OGShadowTLSDigest(shadow->password, random, "C");
    ready = context && shadow->handshake && shadow->incoming && shadow->outgoing &&
        EVP_DigestInit_ex(context, EVP_sha256(), NULL) == 1 &&
        EVP_DigestUpdate(context, shadow->password, strlen(shadow->password)) == 1 &&
        EVP_DigestUpdate(context, random, OGShadowTLSRandomLength) == 1 &&
        EVP_DigestFinal_ex(context, shadow->mask, &length) == 1 && length == sizeof(shadow->mask);
    EVP_MD_CTX_free(context);
    return ready;
}

static size_t OGShadowTLSOpenRecord(void *context, uint8_t *record, size_t length)
{
    OGShadowTLS *shadow = context;
    size_t body = length - OGShadowTLSHeaderLength;
    uint8_t tag[OGShadowTLSTagLength];
    if (record[0] == OGShadowTLSHandshakeRecord && !shadow->greeted &&
        length >= OGShadowTLSRandomOffset + OGShadowTLSRandomLength && record[OGShadowTLSHeaderLength] == OGShadowTLSServerHello) {
        shadow->greeted = 1;
        return OGShadowTLSGreet(shadow, record + OGShadowTLSRandomOffset) ? length : 0;
    }
    if (record[0] != OGShadowTLSDataRecord || !shadow->greeted || shadow->refused) return length;
    if (body <= OGShadowTLSTagLength) {
        shadow->refused = 1;
        return length;
    }
    body -= OGShadowTLSTagLength;
    if (!OGShadowTLSTag(shadow->handshake, shadow->scratch, record + OGShadowTLSHeaderLength + OGShadowTLSTagLength, body, tag)) return 0;
    if (CRYPTO_memcmp(tag, record + OGShadowTLSHeaderLength, sizeof(tag)) != 0) {
        shadow->refused = 1;
        return length;
    }
    for (size_t i = 0; i < body; i++)
        record[OGShadowTLSHeaderLength + i] = record[OGShadowTLSHeaderLength + OGShadowTLSTagLength + i] ^ shadow->mask[i % sizeof(shadow->mask)];
    record[3] = (uint8_t)(body >> 8);
    record[4] = (uint8_t)body;
    shadow->confirmed = 1;
    return OGShadowTLSHeaderLength + body;
}

static void OGShadowTLSBlend(OGCoreTLS *tls, int fd, const char *serverName)
{
    static const char alphabet[] = "abcdefghijklmnopqrstuvwxyz0123456789";
    char request[1024], token[193];
    uint8_t answer[4096];
    struct timeval wait = {2, 0};
    size_t length = 64 + OGCoreRandomUniform(128);
    int size;
    for (size_t i = 0; i < length; i++) token[i] = alphabet[OGCoreRandomUniform(sizeof(alphabet) - 1)];
    token[length] = 0;
    size = snprintf(request, sizeof(request), "GET / HTTP/1.1\r\nHost: %s\r\nAccept: */*\r\nConnection: close\r\nCookie: session=%s\r\n\r\n", serverName, token);
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &wait, sizeof(wait));
    if (size > 0 && (size_t)size < sizeof(request) && OGCoreTLSWrite(tls, (const uint8_t *)request, (size_t)size)) {
        for (int i = 0; i < 16; i++) {
            ssize_t count = OGCoreTLSRead(tls, answer, sizeof(answer));
            if (count <= 0 && count != OGCoreStreamAgain) break;
        }
    }
}

OGShadowTLS *OGShadowTLSOpen(int fd, const OGShadowTLSOptions *options, OGCoreTLSReport *report, OGShadowTLSFailure *failure)
{
    OGShadowTLS *shadow = calloc(1, sizeof(*shadow));
    OGCoreTLSOptions tlsOptions;
    OGCoreTLS *tls;
    ssize_t left;
    memset(report, 0, sizeof(*report));
    *failure = OGShadowTLSFailureMemory;
    if (!shadow) return NULL;
    if (pthread_mutex_init(&shadow->outgoingLock, NULL) != 0) {
        free(shadow);
        return NULL;
    }
    shadow->fd = fd;
    shadow->password = strdup(options->password);
    shadow->scratch = HMAC_CTX_new();
    shadow->outgoingScratch = HMAC_CTX_new();
    if (!shadow->password || !shadow->scratch || !shadow->outgoingScratch) {
        OGShadowTLSClose(shadow);
        return NULL;
    }
    memset(&tlsOptions, 0, sizeof(tlsOptions));
    tlsOptions.serverName = options->serverName;
    tlsOptions.profile = options->profile;
    tlsOptions.trust = options->trust;
    tlsOptions.timeoutSeconds = options->timeoutSeconds;
    tlsOptions.signHello = OGShadowTLSSignHello;
    tlsOptions.openRecord = OGShadowTLSOpenRecord;
    tlsOptions.recordContext = shadow;
    tls = OGCoreTLSConnect(fd, &tlsOptions, report);
    if (!tls) {
        *failure = OGShadowTLSFailureHandshake;
        OGShadowTLSClose(shadow);
        return NULL;
    }
    if (report->version != OGShadowTLSModernVersion || !shadow->confirmed || shadow->refused) {
        *failure = report->version != OGShadowTLSModernVersion ? OGShadowTLSFailureVersion : OGShadowTLSFailureIdentity;
        OGShadowTLSBlend(tls, fd, options->serverName);
        OGCoreTLSClose(tls);
        OGShadowTLSClose(shadow);
        return NULL;
    }
    left = OGCoreTLSAbandon(tls, shadow->input, sizeof(shadow->input));
    if (left < 0) {
        OGShadowTLSClose(shadow);
        return NULL;
    }
    shadow->inputEnd = (size_t)left;
    *failure = OGShadowTLSFailureNone;
    return shadow;
}

static int OGShadowTLSNextRecord(OGShadowTLS *shadow)
{
    size_t available = shadow->inputEnd - shadow->inputStart, body;
    uint8_t *record = shadow->input + shadow->inputStart;
    uint8_t *payload = record + OGShadowTLSHeaderLength + OGShadowTLSTagLength;
    uint8_t tag[OGShadowTLSTagLength];
    if (available < OGShadowTLSHeaderLength) return 0;
    body = OGShadowTLSRead16(record + 3);
    if (record[0] != OGShadowTLSDataRecord || record[1] != 3 || record[2] != 3 || body < OGShadowTLSTagLength || body > OGShadowTLSBodyLimit) return -1;
    if (available < OGShadowTLSHeaderLength + body) return 0;
    shadow->inputStart += OGShadowTLSHeaderLength + body;
    body -= OGShadowTLSTagLength;
    if (shadow->handshake) {
        if (!OGShadowTLSTag(shadow->handshake, shadow->scratch, payload, body, tag)) return -1;
        if (CRYPTO_memcmp(tag, record + OGShadowTLSHeaderLength, sizeof(tag)) == 0) return 1;
        HMAC_CTX_free(shadow->handshake);
        shadow->handshake = NULL;
    }
    if (!OGShadowTLSTag(shadow->incoming, shadow->scratch, payload, body, tag) ||
        CRYPTO_memcmp(tag, record + OGShadowTLSHeaderLength, sizeof(tag)) != 0 ||
        HMAC_Update(shadow->incoming, tag, sizeof(tag)) != 1) return -1;
    shadow->plainStart = (size_t)(payload - shadow->input);
    shadow->plainEnd = shadow->plainStart + body;
    return 1;
}

ssize_t OGShadowTLSRead(OGShadowTLS *shadow, uint8_t *bytes, size_t capacity)
{
    int filled = 0;
    if (!capacity) return OGCoreStreamAgain;
    for (;;) {
        int taken;
        ssize_t count;
        if (shadow->plainEnd > shadow->plainStart) {
            size_t length = shadow->plainEnd - shadow->plainStart;
            if (length > capacity) length = capacity;
            memcpy(bytes, shadow->input + shadow->plainStart, length);
            shadow->plainStart += length;
            return (ssize_t)length;
        }
        if (shadow->closed) return 0;
        if (shadow->failed) return -1;
        taken = OGShadowTLSNextRecord(shadow);
        if (taken < 0) {
            shadow->failed = 1;
            return -1;
        }
        if (taken > 0) {
            filled = 1;
            continue;
        }
        if (filled) return OGCoreStreamAgain;
        if (shadow->inputStart == shadow->inputEnd) shadow->inputStart = shadow->inputEnd = 0;
        if (shadow->inputStart && sizeof(shadow->input) - shadow->inputEnd < OGShadowTLSBodyLimit + OGShadowTLSHeaderLength) {
            memmove(shadow->input, shadow->input + shadow->inputStart, shadow->inputEnd - shadow->inputStart);
            shadow->inputEnd -= shadow->inputStart;
            shadow->inputStart = 0;
        }
        do {
            count = recv(shadow->fd, shadow->input + shadow->inputEnd, sizeof(shadow->input) - shadow->inputEnd, 0);
        } while (count < 0 && errno == EINTR);
        if (count == 0) {
            shadow->closed = 1;
            return 0;
        }
        if (count < 0) {
            shadow->failed = 1;
            return -1;
        }
        shadow->inputEnd += (size_t)count;
        filled = 1;
    }
}

int OGShadowTLSWrite(OGShadowTLS *shadow, const uint8_t *bytes, size_t length)
{
    size_t offset = 0;
    uint8_t *record;
    int written;
    if (!length) return 1;
    record = malloc(OGShadowTLSHeaderLength + OGShadowTLSTagLength + (length < OGShadowTLSPayloadLimit ? length : (size_t)OGShadowTLSPayloadLimit));
    if (!record) return 0;
    pthread_mutex_lock(&shadow->outgoingLock);
    written = !shadow->writeFailed;
    while (written && offset < length) {
        size_t chunk = length - offset < OGShadowTLSPayloadLimit ? length - offset : (size_t)OGShadowTLSPayloadLimit;
        size_t body = chunk + OGShadowTLSTagLength, total = OGShadowTLSHeaderLength + body, sent = 0;
        uint8_t *tag = record + OGShadowTLSHeaderLength;
        record[0] = OGShadowTLSDataRecord;
        record[1] = 3;
        record[2] = 3;
        record[3] = (uint8_t)(body >> 8);
        record[4] = (uint8_t)body;
        memcpy(tag + OGShadowTLSTagLength, bytes + offset, chunk);
        written = OGShadowTLSTag(shadow->outgoing, shadow->outgoingScratch, bytes + offset, chunk, tag) &&
            HMAC_Update(shadow->outgoing, tag, OGShadowTLSTagLength) == 1;
        while (written && sent < total) {
            ssize_t count = OGCoreSocketSend(shadow->fd, record + sent, total - sent);
            if (count > 0) sent += (size_t)count;
            else if (count == 0 || errno != EINTR) written = 0;
        }
        offset += chunk;
    }
    if (!written) shadow->writeFailed = 1;
    pthread_mutex_unlock(&shadow->outgoingLock);
    free(record);
    return written;
}

int OGShadowTLSPending(const OGShadowTLS *shadow)
{
    size_t available = shadow->inputEnd - shadow->inputStart;
    if (shadow->plainEnd > shadow->plainStart) return 1;
    return available >= OGShadowTLSHeaderLength && available >= OGShadowTLSHeaderLength + OGShadowTLSRead16(shadow->input + shadow->inputStart + 3);
}

typedef struct {
    OGShadowTLS *shadow;
    int fd;
} OGShadowTLSBridge;

static void *OGShadowTLSRunBridge(void *argument)
{
    OGShadowTLSBridge *bridge = argument;
    OGShadowTLS *shadow = bridge->shadow;
    int remote = shadow->fd, local = bridge->fd;
    uint8_t *outgoing = malloc(16384), *held = malloc(16384);
    size_t heldStart = 0, heldEnd = 0;
    while (outgoing && held) {
        int waiting = heldEnd > heldStart;
        struct pollfd items[2] = {{local, (short)(POLLIN | (waiting ? POLLOUT : 0)), 0}, {waiting ? -1 : remote, POLLIN, 0}};
        int pending = !waiting && OGShadowTLSPending(shadow);
        int ready = poll(items, 2, pending ? 0 : -1);
        if (ready < 0 && errno == EINTR) continue;
        if (ready < 0) break;
        if (items[0].revents & (POLLIN | POLLHUP | POLLERR | POLLNVAL)) {
            ssize_t count = recv(local, outgoing, 16384, 0);
            if (count == 0 || (count < 0 && errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR)) break;
            if (count > 0 && !OGShadowTLSWrite(shadow, outgoing, (size_t)count)) break;
        }
        if (!waiting && (pending || items[1].revents)) {
            ssize_t count = OGShadowTLSRead(shadow, held, 16384);
            if (count == OGCoreStreamAgain) continue;
            if (count <= 0) break;
            heldStart = 0;
            heldEnd = (size_t)count;
        }
        if (heldEnd > heldStart) {
            ssize_t count = OGCoreSocketSend(local, held + heldStart, heldEnd - heldStart);
            if (count > 0) heldStart += (size_t)count;
            else if (count == 0 || (errno != EAGAIN && errno != EWOULDBLOCK && errno != ENOBUFS && errno != EINTR)) break;
        }
    }
    free(outgoing);
    free(held);
    OGShadowTLSClose(shadow);
    close(remote);
    close(local);
    free(bridge);
    return NULL;
}

int OGShadowTLSDetach(OGShadowTLS *shadow)
{
    OGShadowTLSBridge *bridge = malloc(sizeof(*bridge));
    int pair[2] = {-1, -1}, size = OGShadowTLSBridgeBuffer, flags;
    pthread_t thread;
    if (!bridge) return -1;
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, pair) != 0) {
        free(bridge);
        return -1;
    }
    for (int i = 0; i < 2; i++) {
        setsockopt(pair[i], SOL_SOCKET, SO_SNDBUF, &size, sizeof(size));
        setsockopt(pair[i], SOL_SOCKET, SO_RCVBUF, &size, sizeof(size));
        fcntl(pair[i], F_SETFD, FD_CLOEXEC);
    }
    flags = fcntl(pair[1], F_GETFL, 0);
    bridge->shadow = shadow;
    bridge->fd = pair[1];
    if (OGCoreSocketPrepare(pair[0]) != 0 || OGCoreSocketPrepare(pair[1]) != 0 || flags < 0 || fcntl(pair[1], F_SETFL, flags | O_NONBLOCK) != 0 ||
        pthread_create(&thread, NULL, OGShadowTLSRunBridge, bridge) != 0) {
        close(pair[0]);
        close(pair[1]);
        free(bridge);
        return -1;
    }
    pthread_detach(thread);
    return pair[0];
}

void OGShadowTLSClose(OGShadowTLS *shadow)
{
    if (!shadow) return;
    HMAC_CTX_free(shadow->handshake);
    HMAC_CTX_free(shadow->incoming);
    HMAC_CTX_free(shadow->outgoing);
    HMAC_CTX_free(shadow->scratch);
    HMAC_CTX_free(shadow->outgoingScratch);
    if (shadow->password) {
        OPENSSL_cleanse(shadow->password, strlen(shadow->password));
        free(shadow->password);
    }
    pthread_mutex_destroy(&shadow->outgoingLock);
    OPENSSL_cleanse(shadow, sizeof(*shadow));
    free(shadow);
}
