#ifndef ONEGRAM_ARMV6
#include "OGTurbo.h"
#include "OGCoreSupport.h"
#include "blake2s.h"
#include "monocypher.h"
#include "../thirdparty/TgVoipWebrtcIOS6/src/tgcalls/v2/ikcp.h"
#include <errno.h>
#include <poll.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <time.h>
#ifdef __APPLE__
#include <mach/mach_time.h>
#endif

#ifdef MSG_NOSIGNAL
#define OG_TURBO_SEND_FLAGS (MSG_DONTWAIT | MSG_NOSIGNAL)
#else
#define OG_TURBO_SEND_FLAGS MSG_DONTWAIT
#endif

enum {
    OGTurboSynchronize = 0,
    OGTurboFinish = 1,
    OGTurboPush = 2,
    OGTurboNothing = 3,
    OGTurboUpdateWindow = 4
};

enum {
    OGTurboHeaderSize = 8,
    OGTurboStreamId = 3,
    OGTurboReadLimit = 16384,
    OGTurboNoiseLimit = 4096,
    OGTurboTagSize = 16,
    OGTurboStreamWindow = 1048576,
    OGTurboInitialPeerWindow = 262144,
    OGTurboLocalLimit = 262144,
    OGTurboKeepalive = 10000,
    OGTurboSegmentBatch = 64,
    OGTurboScratchSize = 65536
};

typedef struct {
    uint8_t *bytes;
    size_t start;
    size_t end;
    size_t capacity;
} OGTurboBuffer;

struct OGTurbo {
    ikcpcb *kcp;
    OGTurboOutput output;
    void *context;
    int window;
    int noise;
    int ready;
    int failed;
    int remoteClosed;
    uint8_t ephemeral[32];
    uint8_t serverKey[32];
    uint8_t hash[32];
    uint8_t chain[32];
    uint8_t sendKey[32];
    uint8_t receiveKey[32];
    uint64_t sendNonce;
    uint64_t receiveNonce;
    OGTurboBuffer records;
    OGTurboBuffer frames;
    OGTurboBuffer local;
    uint8_t *scratch;
    uint32_t written;
    uint32_t peerConsumed;
    uint32_t peerWindow;
    uint32_t consumed;
    uint32_t increment;
    uint32_t lastKeepalive;
};

uint32_t OGTurboClock(void)
{
#ifdef __APPLE__
    static mach_timebase_info_data_t info;
    if (!info.denom) mach_timebase_info(&info);
    return (uint32_t)(mach_absolute_time() / info.denom * info.numer / 1000000);
#else
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return (uint32_t)((uint64_t)now.tv_sec * 1000 + (uint64_t)now.tv_nsec / 1000000);
#endif
}

static void OGTurboStore16(uint8_t *bytes, uint16_t value)
{
    bytes[0] = (uint8_t)value;
    bytes[1] = (uint8_t)(value >> 8);
}

static void OGTurboStore32(uint8_t *bytes, uint32_t value)
{
    bytes[0] = (uint8_t)value;
    bytes[1] = (uint8_t)(value >> 8);
    bytes[2] = (uint8_t)(value >> 16);
    bytes[3] = (uint8_t)(value >> 24);
}

static uint32_t OGTurboLoad32(const uint8_t *bytes)
{
    return (uint32_t)bytes[0] | ((uint32_t)bytes[1] << 8) | ((uint32_t)bytes[2] << 16) | ((uint32_t)bytes[3] << 24);
}

static size_t OGTurboAvailable(const OGTurboBuffer *buffer)
{
    return buffer->end - buffer->start;
}

static int OGTurboAppend(OGTurboBuffer *buffer, const uint8_t *bytes, size_t length)
{
    if (buffer->start == buffer->end) buffer->start = buffer->end = 0;
    if (buffer->capacity - buffer->end < length && buffer->start) {
        memmove(buffer->bytes, buffer->bytes + buffer->start, buffer->end - buffer->start);
        buffer->end -= buffer->start;
        buffer->start = 0;
    }
    if (buffer->capacity - buffer->end < length) {
        size_t capacity = buffer->capacity ? buffer->capacity : 4096;
        while (capacity - buffer->end < length) {
            if (capacity > ((size_t)1 << 26)) return 0;
            capacity *= 2;
        }
        uint8_t *bytes2 = realloc(buffer->bytes, capacity);
        if (!bytes2) return 0;
        buffer->bytes = bytes2;
        buffer->capacity = capacity;
    }
    memcpy(buffer->bytes + buffer->end, bytes, length);
    buffer->end += length;
    return 1;
}

static void OGTurboRelease(OGTurboBuffer *buffer)
{
    free(buffer->bytes);
    memset(buffer, 0, sizeof(*buffer));
}

static void OGTurboNonce(uint8_t nonce[12], uint64_t counter)
{
    memset(nonce, 0, 4);
    for (int i = 0; i < 8; ++i) nonce[4 + i] = (uint8_t)(counter >> (8 * i));
}

static void OGTurboSeal(const uint8_t key[32], uint64_t counter, const uint8_t *ad, size_t adLength,
                        const uint8_t *plain, size_t length, uint8_t *out)
{
    uint8_t nonce[12];
    crypto_aead_ctx context;
    OGTurboNonce(nonce, counter);
    crypto_aead_init_ietf(&context, key, nonce);
    crypto_aead_write(&context, out, out + length, ad, adLength, plain, length);
    crypto_wipe(&context, sizeof(context));
}

static int OGTurboOpen(const uint8_t key[32], uint64_t counter, const uint8_t *ad, size_t adLength,
                       const uint8_t *cipher, size_t length, uint8_t *out)
{
    if (length < OGTurboTagSize) return 0;
    length -= OGTurboTagSize;
    uint8_t nonce[12];
    crypto_aead_ctx context;
    OGTurboNonce(nonce, counter);
    crypto_aead_init_ietf(&context, key, nonce);
    int result = crypto_aead_read(&context, out, cipher + length, ad, adLength, cipher, length);
    crypto_wipe(&context, sizeof(context));
    return result == 0;
}

static void OGTurboMixHash(OGTurbo *turbo, const uint8_t *bytes, size_t length)
{
    blake2s_state state;
    blake2s_init(&state, 32);
    blake2s_update(&state, turbo->hash, 32);
    blake2s_update(&state, bytes, length);
    blake2s_final(&state, turbo->hash);
}

static void OGTurboDerive(const uint8_t chain[32], const uint8_t *input, size_t length, uint8_t first[32], uint8_t second[32])
{
    uint8_t temporary[32];
    uint8_t block[33];
    uint8_t one = 1;
    blake2s_hmac(temporary, chain, 32, input, length);
    blake2s_hmac(block, temporary, 32, &one, 1);
    block[32] = 2;
    blake2s_hmac(second, temporary, 32, block, 33);
    memcpy(first, block, 32);
    crypto_wipe(temporary, sizeof(temporary));
    crypto_wipe(block, sizeof(block));
}

static void OGTurboMixKey(OGTurbo *turbo, const uint8_t secret[32], uint8_t key[32])
{
    uint8_t chain[32];
    OGTurboDerive(turbo->chain, secret, 32, chain, key);
    memcpy(turbo->chain, chain, 32);
    crypto_wipe(chain, sizeof(chain));
}

static int OGTurboKCPOutput(const char *bytes, int length, ikcpcb *kcp, void *user)
{
    OGTurbo *turbo = user;
    if (length > 0) turbo->output((const uint8_t *)bytes, (size_t)length, turbo->context);
    return 0;
}

static int OGTurboQueue(OGTurbo *turbo, const uint8_t *bytes, size_t length)
{
    size_t batch = (size_t)turbo->kcp->mss * OGTurboSegmentBatch;
    while (length) {
        size_t take = length < batch ? length : batch;
        int sent = ikcp_send(turbo->kcp, (const char *)bytes, (int)take);
        if (sent < 0) return 0;
        bytes += take;
        length -= take;
    }
    return 1;
}

static int OGTurboTransmit(OGTurbo *turbo, const uint8_t *bytes, size_t length)
{
    if (!turbo->noise) return OGTurboQueue(turbo, bytes, length);
    uint8_t record[2 + OGTurboNoiseLimit + OGTurboTagSize];
    while (length) {
        size_t take = length < OGTurboNoiseLimit ? length : OGTurboNoiseLimit;
        size_t sealed = take + OGTurboTagSize;
        record[0] = (uint8_t)(sealed >> 8);
        record[1] = (uint8_t)sealed;
        OGTurboSeal(turbo->sendKey, turbo->sendNonce++, NULL, 0, bytes, take, record + 2);
        if (!OGTurboQueue(turbo, record, sealed + 2)) return 0;
        bytes += take;
        length -= take;
    }
    return 1;
}

static int OGTurboFrame(OGTurbo *turbo, uint8_t command, uint32_t stream, const uint8_t *payload, size_t length)
{
    uint8_t header[OGTurboHeaderSize];
    uint8_t frame[OGTurboHeaderSize + OGTurboReadLimit];
    if (length > OGTurboReadLimit) return 0;
    header[0] = 2;
    header[1] = command;
    OGTurboStore16(header + 2, (uint16_t)length);
    OGTurboStore32(header + 4, stream);
    memcpy(frame, header, sizeof(header));
    if (length) memcpy(frame + OGTurboHeaderSize, payload, length);
    return OGTurboTransmit(turbo, frame, OGTurboHeaderSize + length);
}

static int OGTurboOpenStream(OGTurbo *turbo)
{
    turbo->ready = 1;
    turbo->lastKeepalive = OGTurboClock();
    return OGTurboFrame(turbo, OGTurboSynchronize, OGTurboStreamId, NULL, 0);
}

static int OGTurboFrames(OGTurbo *turbo, const uint8_t *bytes, size_t length)
{
    if (!OGTurboAppend(&turbo->frames, bytes, length)) return 0;
    while (OGTurboAvailable(&turbo->frames) >= OGTurboHeaderSize) {
        const uint8_t *header = turbo->frames.bytes + turbo->frames.start;
        size_t size = (size_t)header[2] | ((size_t)header[3] << 8);
        if (header[0] != 1 && header[0] != 2) return 0;
        if (OGTurboAvailable(&turbo->frames) < OGTurboHeaderSize + size) break;
        uint8_t command = header[1];
        uint32_t stream = OGTurboLoad32(header + 4);
        const uint8_t *payload = header + OGTurboHeaderSize;
        if (stream == OGTurboStreamId) {
            if (command == OGTurboPush && size) {
                if (!OGTurboAppend(&turbo->local, payload, size)) return 0;
            } else if (command == OGTurboFinish) {
                turbo->remoteClosed = 1;
            } else if (command == OGTurboUpdateWindow && size >= 8) {
                turbo->peerConsumed = OGTurboLoad32(payload);
                turbo->peerWindow = OGTurboLoad32(payload + 4);
            }
        }
        turbo->frames.start += OGTurboHeaderSize + size;
    }
    return 1;
}

static int OGTurboFinishHandshake(OGTurbo *turbo, const uint8_t *message, size_t length)
{
    uint8_t shared[32];
    uint8_t key[32];
    uint8_t empty[1];
    if (length != 32 + OGTurboTagSize) return 0;
    OGTurboMixHash(turbo, message, 32);
    crypto_x25519(shared, turbo->ephemeral, message);
    OGTurboMixKey(turbo, shared, key);
    int opened = OGTurboOpen(key, 0, turbo->hash, 32, message + 32, OGTurboTagSize, empty);
    crypto_wipe(shared, sizeof(shared));
    crypto_wipe(key, sizeof(key));
    if (!opened) return 0;
    OGTurboMixHash(turbo, message + 32, OGTurboTagSize);
    OGTurboDerive(turbo->chain, NULL, 0, turbo->sendKey, turbo->receiveKey);
    crypto_wipe(turbo->ephemeral, sizeof(turbo->ephemeral));
    crypto_wipe(turbo->chain, sizeof(turbo->chain));
    return OGTurboOpenStream(turbo);
}

static int OGTurboRecords(OGTurbo *turbo, const uint8_t *bytes, size_t length)
{
    if (!OGTurboAppend(&turbo->records, bytes, length)) return 0;
    uint8_t plain[65535];
    while (OGTurboAvailable(&turbo->records) >= 2) {
        const uint8_t *record = turbo->records.bytes + turbo->records.start;
        size_t size = ((size_t)record[0] << 8) | record[1];
        if (OGTurboAvailable(&turbo->records) < 2 + size) break;
        turbo->records.start += 2 + size;
        if (!turbo->ready) {
            if (!OGTurboFinishHandshake(turbo, record + 2, size)) return 0;
            continue;
        }
        if (size < OGTurboTagSize ||
            !OGTurboOpen(turbo->receiveKey, turbo->receiveNonce++, NULL, 0, record + 2, size, plain) ||
            !OGTurboFrames(turbo, plain, size - OGTurboTagSize)) return 0;
    }
    return 1;
}

static int OGTurboDrain(OGTurbo *turbo)
{
    while (OGTurboAvailable(&turbo->local) < OGTurboLocalLimit) {
        int size = ikcp_peeksize(turbo->kcp);
        if (size <= 0) break;
        if (size > OGTurboScratchSize) return 0;
        int received = ikcp_recv(turbo->kcp, (char *)turbo->scratch, OGTurboScratchSize);
        if (received <= 0) break;
        int handled = turbo->noise ? OGTurboRecords(turbo, turbo->scratch, (size_t)received) :
            OGTurboFrames(turbo, turbo->scratch, (size_t)received);
        if (!handled) return 0;
    }
    return 1;
}

static int OGTurboStartHandshake(OGTurbo *turbo)
{
    static const char protocol[] = "Noise_NK_25519_ChaChaPoly_BLAKE2s";
    static const char prologue[] = "dnstt 2020-04-13";
    uint8_t message[2 + 32 + OGTurboTagSize];
    uint8_t shared[32];
    uint8_t key[32];
    blake2s(turbo->hash, 32, NULL, 0, protocol, sizeof(protocol) - 1);
    memcpy(turbo->chain, turbo->hash, 32);
    OGTurboMixHash(turbo, (const uint8_t *)prologue, sizeof(prologue) - 1);
    OGTurboMixHash(turbo, turbo->serverKey, 32);
    arc4random_buf(turbo->ephemeral, sizeof(turbo->ephemeral));
    crypto_x25519_public_key(message + 2, turbo->ephemeral);
    OGTurboMixHash(turbo, message + 2, 32);
    crypto_x25519(shared, turbo->ephemeral, turbo->serverKey);
    OGTurboMixKey(turbo, shared, key);
    OGTurboSeal(key, 0, turbo->hash, 32, NULL, 0, message + 2 + 32);
    OGTurboMixHash(turbo, message + 2 + 32, OGTurboTagSize);
    crypto_wipe(shared, sizeof(shared));
    crypto_wipe(key, sizeof(key));
    message[0] = 0;
    message[1] = 32 + OGTurboTagSize;
    return OGTurboQueue(turbo, message, sizeof(message));
}

OGTurbo *OGTurboCreate(int mtu, int window, const uint8_t *serverKey, OGTurboOutput output, void *context)
{
    if (mtu < 64 || window < 1 || !output) return NULL;
    OGTurbo *turbo = calloc(1, sizeof(OGTurbo));
    if (!turbo) return NULL;
    turbo->output = output;
    turbo->context = context;
    turbo->window = window;
    turbo->peerWindow = OGTurboInitialPeerWindow;
    turbo->scratch = malloc(OGTurboScratchSize);
    turbo->kcp = ikcp_create(arc4random(), turbo);
    if (!turbo->scratch || !turbo->kcp) {
        OGTurboDestroy(turbo);
        return NULL;
    }
    ikcp_setoutput(turbo->kcp, OGTurboKCPOutput);
    ikcp_setmtu(turbo->kcp, mtu);
    ikcp_wndsize(turbo->kcp, window, window);
    ikcp_nodelay(turbo->kcp, 0, 10, 0, 1);
    turbo->kcp->stream = 1;
    int started;
    if (serverKey) {
        turbo->noise = 1;
        memcpy(turbo->serverKey, serverKey, 32);
        started = OGTurboStartHandshake(turbo);
    } else {
        started = OGTurboOpenStream(turbo);
    }
    if (!started) {
        OGTurboDestroy(turbo);
        return NULL;
    }
    ikcp_update(turbo->kcp, OGTurboClock());
    return turbo;
}

void OGTurboDestroy(OGTurbo *turbo)
{
    if (!turbo) return;
    if (turbo->kcp) ikcp_release(turbo->kcp);
    OGTurboRelease(&turbo->records);
    OGTurboRelease(&turbo->frames);
    OGTurboRelease(&turbo->local);
    free(turbo->scratch);
    crypto_wipe(turbo, sizeof(*turbo));
    free(turbo);
}

void OGTurboInput(OGTurbo *turbo, const uint8_t *packet, size_t length)
{
    if (!turbo || turbo->failed || !length) return;
    if (ikcp_input(turbo->kcp, (const char *)packet, (long)length) == 0 && !OGTurboDrain(turbo)) turbo->failed = 1;
}

int OGTurboUpdate(OGTurbo *turbo, int *waitMilliseconds)
{
    uint32_t now = OGTurboClock();
    if (turbo->ready && now - turbo->lastKeepalive >= OGTurboKeepalive) {
        turbo->lastKeepalive = now;
        if (!OGTurboFrame(turbo, OGTurboNothing, 0, NULL, 0)) turbo->failed = 1;
    }
    ikcp_update(turbo->kcp, now);
    if (!OGTurboDrain(turbo)) turbo->failed = 1;
    if (waitMilliseconds) {
        uint32_t next = ikcp_check(turbo->kcp, now);
        int wait = (int)(next - now);
        *waitMilliseconds = wait < 1 ? 1 : wait > 100 ? 100 : wait;
    }
    return !turbo->failed && turbo->kcp->state != (IUINT32)-1;
}

short OGTurboLocalEvents(const OGTurbo *turbo)
{
    short events = 0;
    if (OGTurboAvailable(&turbo->local)) events |= POLLOUT;
    if (turbo->ready && !turbo->remoteClosed && ikcp_waitsnd(turbo->kcp) < turbo->window &&
        turbo->written - turbo->peerConsumed < turbo->peerWindow) events |= POLLIN;
    return events;
}

static int OGTurboDeliver(OGTurbo *turbo, int local)
{
    while (OGTurboAvailable(&turbo->local)) {
        ssize_t sent = send(local, turbo->local.bytes + turbo->local.start, OGTurboAvailable(&turbo->local), OG_TURBO_SEND_FLAGS);
        if (sent < 0 && errno == EINTR) continue;
        if (sent < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) break;
        if (sent <= 0) return 0;
        turbo->local.start += (size_t)sent;
        int first = turbo->consumed == 0;
        turbo->consumed += (uint32_t)sent;
        turbo->increment += (uint32_t)sent;
        if (first || turbo->increment >= OGTurboStreamWindow / 2) {
            uint8_t update[8];
            OGTurboStore32(update, turbo->consumed);
            OGTurboStore32(update + 4, OGTurboStreamWindow);
            turbo->increment = 0;
            if (!OGTurboFrame(turbo, OGTurboUpdateWindow, OGTurboStreamId, update, sizeof(update))) return 0;
        }
    }
    return OGTurboDrain(turbo);
}

int OGTurboPump(OGTurbo *turbo, int local, short revents)
{
    if (turbo->failed || !OGTurboDeliver(turbo, local)) return 0;
    if (turbo->remoteClosed && !OGTurboAvailable(&turbo->local)) return 0;
    if (revents & POLLIN) {
        uint8_t buffer[OGTurboReadLimit];
        while (OGTurboLocalEvents(turbo) & POLLIN) {
            uint32_t allowed = turbo->peerWindow - (turbo->written - turbo->peerConsumed);
            size_t capacity = allowed < sizeof(buffer) ? allowed : sizeof(buffer);
            ssize_t received = recv(local, buffer, capacity, MSG_DONTWAIT);
            if (received < 0 && errno == EINTR) continue;
            if (received < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) break;
            if (received <= 0) {
                OGTurboFrame(turbo, OGTurboFinish, OGTurboStreamId, NULL, 0);
                ikcp_flush(turbo->kcp);
                return 0;
            }
            if (!OGTurboFrame(turbo, OGTurboPush, OGTurboStreamId, buffer, (size_t)received)) return 0;
            turbo->written += (uint32_t)received;
        }
        ikcp_flush(turbo->kcp);
    } else if (revents & (POLLHUP | POLLERR | POLLNVAL)) {
        return 0;
    }
    return 1;
}

int OGTurboReady(const OGTurbo *turbo)
{
    return turbo && turbo->ready && !turbo->failed;
}

void OGTurboKick(OGTurbo *turbo)
{
    uint32_t now = OGTurboClock();
    for (struct IQUEUEHEAD *node = turbo->kcp->snd_buf.next; node != &turbo->kcp->snd_buf; node = node->next) {
        struct IKCPSEG *segment = iqueue_entry(node, struct IKCPSEG, node);
        segment->resendts = now;
        segment->rto = (IUINT32)turbo->kcp->rx_rto;
    }
    ikcp_update(turbo->kcp, now);
    ikcp_flush(turbo->kcp);
}
#endif
