#ifndef ONEGRAM_ARMV6
#include "OGObfs4.h"
#include "OGCoreSocket.h"
#include "OGCoreSOCKS.h"
#include "OGCoreSupport.h"
#include "monocypher.h"
#include <sodium/crypto_secretbox.h>
#include <sodium/core.h>
#include <openssl/evp.h>
#include <openssl/hmac.h>
#include <openssl/rand.h>
#include <openssl/core_names.h>
#include <openssl/params.h>
#include <errno.h>
#include <poll.h>
#include <string.h>
#include <stdio.h>
#include <time.h>
#include <unistd.h>

#define OG_NTOR "ntor-curve25519-sha256-1"

typedef struct {
    EVP_MAC_CTX *mask;
    uint8_t key[32], nonce[24], feedback[8];
} OGDirection;

typedef struct {
    OGDirection tx, rx;
    uint8_t buffer[8192 + 32];
    size_t count, expected;
} OGSession;

static int sendBytes(int fd, const uint8_t *data, size_t n)
{
    while (n) {
        ssize_t sent = OGCoreSocketSend(fd, data, n);
        if (sent < 0 && errno == EINTR) continue;
        if (sent <= 0) return 0;
        data += sent;
        n -= sent;
    }
    return 1;
}

static int digest(const void *key, int size, const uint8_t *data, size_t length, uint8_t out[32])
{
    return HMAC(EVP_sha256(), key, size, data, length, out, NULL) != NULL;
}

static int initDirection(OGDirection *d, const uint8_t *material)
{
    memcpy(d->key, material, 32);
    memcpy(d->nonce, material + 32, 16);
    memcpy(d->feedback, material + 64, 8);
    EVP_MAC *mac = EVP_MAC_fetch(NULL, "SIPHASH", NULL);
    if (!mac) return 0;
    d->mask = EVP_MAC_CTX_new(mac);
    EVP_MAC_free(mac);
    size_t size = 8;
    OSSL_PARAM params[] = {OSSL_PARAM_construct_size_t(OSSL_MAC_PARAM_SIZE, &size), OSSL_PARAM_construct_end()};
    return d->mask && EVP_MAC_init(d->mask, material + 48, 16, params);
}

static int nextFrame(OGDirection *d, uint8_t header[2])
{
    if (!EVP_MAC_update(d->mask, d->feedback, 8)) return 0;
    EVP_MAC_CTX *snapshot = EVP_MAC_CTX_dup(d->mask);
    size_t n = 0;
    if (!snapshot) return 0;
    int ok = EVP_MAC_final(snapshot, d->feedback, &n, 8);
    EVP_MAC_CTX_free(snapshot);
    if (!ok || n != 8) return 0;
    header[0] ^= d->feedback[0];
    header[1] ^= d->feedback[1];
    for (int i = 23; i >= 16; --i) if (++d->nonce[i]) return 1;
    return 0;
}

static int derive(OGSession *s, const uint8_t *cert, const uint8_t *secret, const uint8_t *representative)
{
    static const char extract[] = OG_NTOR ":key_extract", verify[] = OG_NTOR ":key_verify";
    static const char label[] = OG_NTOR ":mac", expand[] = OG_NTOR ":key_expand";
    struct {
        uint8_t input[256], auth[256], seed[32], prk[32], tag[32], block[96], keys[160];
    } tmp = {0};
    uint8_t *p = tmp.input + 64;
    const uint8_t *b = cert + 20;
    int ok = 0;
    memcpy(p, b, 32);
    memcpy(p + 32, b, 32);
    crypto_elligator_map(p + 64, representative);
    crypto_elligator_map(p + 96, s->buffer);
    memcpy(p + 128, OG_NTOR, sizeof(OG_NTOR) - 1);
    memcpy(p + 128 + sizeof(OG_NTOR) - 1, cert, 20);
    size_t suffix = 128 + sizeof(OG_NTOR) - 1 + 20;
    crypto_x25519(tmp.input, secret, p + 96);
    crypto_x25519(tmp.input + 32, secret, b);
    const uint8_t zero[32] = {0};
    if (!crypto_verify32(tmp.input, zero) || !crypto_verify32(tmp.input + 32, zero)) goto done;
    if (!digest(extract, sizeof(extract)-1, tmp.input, 64 + suffix, tmp.seed) ||
        !digest(verify, sizeof(verify)-1, tmp.input, 64 + suffix, tmp.auth)) goto done;
    memcpy(tmp.auth + 32, p, suffix);
    memcpy(tmp.auth + 32 + suffix, "Server", 6);
    if (!digest(label, sizeof(label)-1, tmp.auth, 38 + suffix, tmp.tag) ||
        crypto_verify32(tmp.tag, s->buffer + 32)) goto done;
    if (!digest(extract, sizeof(extract)-1, tmp.seed, 32, tmp.prk)) goto done;
    for (int i = 0; i < 5; ++i) {
        size_t offset = i ? 32 : 0;
        if (i) memcpy(tmp.block, tmp.keys + (i-1)*32, 32);
        memcpy(tmp.block + offset, expand, sizeof(expand)-1);
        tmp.block[offset + sizeof(expand)-1] = i+1;
        if (!digest(tmp.prk, 32, tmp.block, offset + sizeof(expand), tmp.keys + i*32)) goto done;
    }
    ok = initDirection(&s->tx, tmp.keys) && initDirection(&s->rx, tmp.keys + 72);
done:
    crypto_wipe(&tmp, sizeof(tmp));
    return ok;
}

static int handshake(OGSession *s, int fd, const uint8_t *cert, uint8_t secret[32])
{
    uint8_t seed[32], x[32], key[52], tag[32], marker[32];
    char hour[24];
    time_t now = time(NULL);
    int digits = snprintf(hour, sizeof(hour), "%lld", (long long)now / 3600);
    if (digits <= 0 || digits >= (int)sizeof(hour) || RAND_bytes(seed, 32) != 1) return 0;
    crypto_elligator_key_pair(x, secret, seed);
    memcpy(key, cert + 20, 32);
    memcpy(key + 32, cert, 20);
    uint8_t *buf = s->buffer;
    size_t length = 149 + OGCoreRandomUniform(8192 - 149 + 1);
    memcpy(buf, x, 32);
    if (RAND_bytes(buf + 32, length - 64) != 1 || !digest(key, 52, x, 32, tag)) return 0;
    memcpy(buf + length - 32, tag, 16);
    memcpy(buf + length - 16, hour, digits);
    if (!digest(key, 52, buf, length - 16 + digits, tag)) return 0;
    memcpy(buf + length - 16, tag, 16);
    if (!sendBytes(fd, buf, length)) return 0;
    size_t scan = 64;
    while (s->count < 8192 && time(NULL) - now < 30) {
        ssize_t n = recv(fd, buf + s->count, 8192 - s->count, 0);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return 0;
        if (s->count < 32 && s->count + n >= 32 && !digest(key, 52, buf, 32, marker)) return 0;
        s->count += n;
        for (; scan + 32 <= s->count; ++scan) {
            if (crypto_verify16(buf + scan, marker)) continue;
            uint8_t expected[16];
            memcpy(expected, buf + scan + 16, 16);
            memcpy(buf + scan + 16, hour, digits);
            if (!digest(key, 52, buf, scan + 16 + digits, tag) || crypto_verify16(expected, tag) ||
                !derive(s, cert, secret, x)) return 0;
            s->count -= scan + 32;
            memmove(buf, buf + scan + 32, s->count);
            return 1;
        }
    }
    return 0;
}

static int receiveFrames(OGSession *s, int client)
{
    uint8_t plain[1430];
    while (s->count >= 2) {
        if (!s->expected) {
            if (!nextFrame(&s->rx, s->buffer)) return 0;
            s->expected = 2 + 256 * s->buffer[0] + s->buffer[1];
            if (s->expected < 21 || s->expected > 1448) return 0;
        }
        if (s->count < s->expected) break;
        if (crypto_secretbox_open_easy(plain, s->buffer + 2, s->expected - 2, s->rx.nonce, s->rx.key)) return 0;
        size_t length = 256 * plain[1] + plain[2];
        if (length > s->expected - 21) return 0;
        if (plain[0] == 0 && !sendBytes(client, plain + 3, length)) return 0;
        s->count -= s->expected;
        memmove(s->buffer, s->buffer + s->expected, s->count);
        s->expected = 0;
    }
    return 1;
}

static int transmit(OGSession *s, int client, int remote, int iat)
{
    uint8_t frame[1448], plain[1430] = {0};
    size_t limit = iat == 2 ? 1 + OGCoreRandomUniform(1427) : 1427;
    ssize_t n = recv(client, plain + 3, limit, 0);
    if (n < 0 && errno == EINTR) return 1;
    if (n <= 0) return 0;
    plain[1] = n >> 8;
    plain[2] = n & 255;
    size_t length = n + 19 + OGCoreRandomUniform(1428 - n);
    frame[0] = length >> 8;
    frame[1] = length & 255;
    if (!nextFrame(&s->tx, frame) ||
        crypto_secretbox_easy(frame + 2, plain, length - 16, s->tx.nonce, s->tx.key)) return 0;
    if (iat) usleep(OGCoreRandomUniform(10001));
    return sendBytes(remote, frame, length + 2);
}

void OGObfs4Forward(int client, int remote, const uint8_t cert[52], int iat)
{
    OGSession s = {0};
    uint8_t secret[32];
    int ok = sodium_init() >= 0 && handshake(&s, remote, cert, secret);
    crypto_wipe(secret, sizeof(secret));
    if (!ok) OGCoreRejectSOCKSRequest(client, OGCoreSOCKSReplyGeneralFailure);
    struct pollfd fds[] = {{client, POLLIN, 0}, {remote, POLLIN, 0}};
    if (ok && OGCoreSendSOCKSReply(client, 0, 0)) {
        while (receiveFrames(&s, client)) {
            int rc = poll(fds, 2, -1);
            if (rc < 0 && errno == EINTR) continue;
            if (rc <= 0) break;
            if (fds[0].revents & POLLIN) {
                if (!transmit(&s, client, remote, iat)) break;
            } else if (fds[0].revents) break;
            if (fds[1].revents & POLLIN) {
                ssize_t n = recv(remote, s.buffer + s.count, sizeof(s.buffer) - s.count, 0);
                if (n < 0 && errno == EINTR) continue;
                if (n <= 0) break;
                s.count += n;
            } else if (fds[1].revents) break;
        }
    }
    EVP_MAC_CTX_free(s.tx.mask);
    EVP_MAC_CTX_free(s.rx.mask);
    crypto_wipe(&s, sizeof(s));
}

int OGObfs4Probe(int remote, const uint8_t cert[52])
{
    OGSession s = {0};
    uint8_t secret[32];
    int ok = sodium_init() >= 0 && handshake(&s, remote, cert, secret);
    crypto_wipe(secret, sizeof(secret));
    EVP_MAC_CTX_free(s.tx.mask);
    EVP_MAC_CTX_free(s.rx.mask);
    crypto_wipe(&s, sizeof(s));
    return ok;
}
#endif
