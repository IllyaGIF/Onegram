#include "OGCoreQUIC.h"
#include "OGCoreQUICTLS.h"
#include "monocypher.h"

#include <openssl/aes.h>
#include <openssl/evp.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum {
    OGQUICSpaceInitial = 0,
    OGQUICSpaceHandshake = 1,
    OGQUICSpaceApplication = 2,
    OGQUICSpaceCount = 3
};

enum {
    OGQUICFrameCrypto = 1,
    OGQUICFrameStream,
    OGQUICFrameMaxData,
    OGQUICFrameMaxStreamData,
    OGQUICFrameResetStream,
    OGQUICFrameStopSending,
    OGQUICFramePing
};

enum {
    OGQUICSentFrameLimit = 24,
    OGQUICTagLength = 16,
    OGQUICConnectionIDLength = 8,
    OGQUICPacketNumberLength = 4,
    OGQUICMinimumWindow = 2 * OGQUICDatagramLimit,
    OGQUICInitialWindow = 10 * OGQUICDatagramLimit,
    OGQUICDatagramQueueLimit = 256,
    OGQUICReceivedRangeLimit = 32
};

static const uint64_t OGQUICConnectionWindow = 16 * 1024 * 1024;
static const uint64_t OGQUICStreamWindow = 2 * 1024 * 1024;
static const uint64_t OGQUICStreamSendLimit = 512 * 1024;
static const uint64_t OGQUICMaxAckDelay = 25;

typedef struct {
    uint64_t start;
    uint64_t end;
} OGQUICRange;

typedef struct {
    OGQUICRange *ranges;
    size_t count;
    size_t capacity;
} OGQUICRangeSet;

typedef struct {
    OGQUICBuffer data;
    uint64_t base;
    uint64_t sent;
    OGQUICRangeSet acked;
    OGQUICRangeSet lost;
    int fin;
    int finSent;
    int finAcked;
    int finLost;
} OGQUICSendBuffer;

typedef struct {
    OGQUICBuffer data;
    uint64_t readOffset;
    OGQUICRangeSet received;
    uint64_t finalOffset;
    int hasFinal;
} OGQUICReceiveBuffer;

typedef struct {
    uint8_t type;
    uint8_t fin;
    int64_t stream;
    uint64_t offset;
    uint64_t length;
} OGQUICSentFrame;

typedef struct OGQUICSentPacket {
    uint64_t number;
    uint64_t time;
    size_t size;
    int ackEliciting;
    size_t frameCount;
    OGQUICSentFrame frames[OGQUICSentFrameLimit];
    struct OGQUICSentPacket *next;
} OGQUICSentPacket;

typedef struct {
    int ready;
    int cipher;
    uint8_t secret[32];
    uint8_t key[32];
    uint8_t iv[12];
    uint8_t hp[32];
    size_t keyLength;
    EVP_CIPHER_CTX *aead;
    AES_KEY hpSchedule;
} OGQUICKeys;

typedef struct {
    OGQUICKeys send;
    OGQUICKeys receive;
    uint64_t nextNumber;
    int hasReceived;
    uint64_t largestReceived;
    uint64_t largestReceivedTime;
    OGQUICRangeSet received;
    int ackPending;
    int ackImmediate;
    uint64_t ackDeadline;
    OGQUICSentPacket *sent;
    int hasLargestAcked;
    uint64_t largestAcked;
    uint64_t lossTime;
    uint64_t lastAckElicitingTime;
    int probe;
    OGQUICSendBuffer cryptoSend;
    OGQUICReceiveBuffer cryptoReceive;
    int discarded;
} OGQUICSpace;

typedef struct OGQUICStream {
    int64_t id;
    OGQUICSendBuffer send;
    uint64_t sendLimit;
    OGQUICReceiveBuffer receive;
    uint64_t receiveLimit;
    int maxStreamDataPending;
    int resetReceived;
    int resetPending;
    int stopPending;
    uint64_t resetError;
    int accepted;
    struct OGQUICStream *next;
} OGQUICStream;

typedef struct OGQUICDatagram {
    size_t length;
    struct OGQUICDatagram *next;
    uint8_t bytes[1];
} OGQUICDatagram;

struct OGQUICConnection {
    OGQUICOptions options;
    OGQUICTLS *tls;
    int state;
    const char *error;
    char errorText[160];
    uint8_t sourceID[20];
    size_t sourceIDLength;
    uint8_t destinationID[20];
    size_t destinationIDLength;
    uint8_t originalDestinationID[OGQUICConnectionIDLength];
    int receivedServerPacket;
    uint8_t *token;
    size_t tokenLength;
    OGQUICSpace spaces[OGQUICSpaceCount];
    int keyPhase;
    int handshakeConfirmed;
    int handshakeComplete;
    uint64_t smoothedRTT;
    uint64_t rttVariance;
    uint64_t latestRTT;
    uint64_t minRTT;
    int hasRTTSample;
    int ptoCount;
    uint64_t congestionWindow;
    uint64_t slowStartThreshold;
    uint64_t bytesInFlight;
    uint64_t recoveryStart;
    uint64_t peerMaxData;
    uint64_t sentData;
    uint64_t localMaxData;
    uint64_t receivedData;
    uint64_t consumedData;
    int maxDataPending;
    uint64_t peerMaxStreamsBidi;
    uint64_t peerMaxStreamsUni;
    uint64_t openedBidi;
    uint64_t openedUni;
    uint64_t peerStreamDataBidiRemote;
    uint64_t peerStreamDataUni;
    uint64_t peerMaxAckDelay;
    uint64_t peerAckDelayExponent;
    size_t peerMaxDatagram;
    uint64_t peerIdleTimeout;
    OGQUICStream *streams;
    OGQUICDatagram *datagramsOut;
    OGQUICDatagram *datagramsIn;
    size_t datagramsInCount;
    int pathResponsePending;
    uint8_t pathResponse[8];
    int closePending;
    uint64_t closeError;
    int peerClosed;
    uint64_t peerCloseError;
    char closeReason[64];
    uint64_t lastReceived;
    uint64_t lastSent;
    int pingPending;
    int ackElicitingReceived;
};

static void OGInstallTLSKeys(OGQUICConnection *connection);

static void OGQUICRandom(uint8_t *bytes, size_t length)
{
    while (length) {
        uint32_t value = arc4random();
        size_t chunk = length < 4 ? length : 4;
        memcpy(bytes, &value, chunk);
        bytes += chunk;
        length -= chunk;
    }
}

static int OGRangeAdd(OGQUICRangeSet *set, uint64_t start, uint64_t end)
{
    size_t index = 0, merged;
    if (start >= end) return 1;
    while (index < set->count && set->ranges[index].end < start) index++;
    if (index < set->count && set->ranges[index].start <= end) {
        if (start < set->ranges[index].start) set->ranges[index].start = start;
        if (end > set->ranges[index].end) set->ranges[index].end = end;
        merged = index + 1;
        while (merged < set->count && set->ranges[merged].start <= set->ranges[index].end) {
            if (set->ranges[merged].end > set->ranges[index].end) set->ranges[index].end = set->ranges[merged].end;
            merged++;
        }
        if (merged > index + 1) {
            memmove(set->ranges + index + 1, set->ranges + merged, (set->count - merged) * sizeof(OGQUICRange));
            set->count -= merged - index - 1;
        }
        return 1;
    }
    if (set->count == set->capacity) {
        size_t capacity = set->capacity ? set->capacity * 2 : 8;
        OGQUICRange *ranges = realloc(set->ranges, capacity * sizeof(OGQUICRange));
        if (!ranges) return 0;
        set->ranges = ranges;
        set->capacity = capacity;
    }
    memmove(set->ranges + index + 1, set->ranges + index, (set->count - index) * sizeof(OGQUICRange));
    set->ranges[index].start = start;
    set->ranges[index].end = end;
    set->count++;
    return 1;
}

static void OGRangeSubtract(OGQUICRangeSet *set, uint64_t start, uint64_t end)
{
    size_t index = 0;
    while (index < set->count) {
        OGQUICRange *range = &set->ranges[index];
        if (range->end <= start || range->start >= end) {
            index++;
            continue;
        }
        if (range->start >= start && range->end <= end) {
            memmove(set->ranges + index, set->ranges + index + 1, (set->count - index - 1) * sizeof(OGQUICRange));
            set->count--;
            continue;
        }
        if (range->start < start && range->end > end) {
            uint64_t tail = range->end;
            range->end = start;
            OGRangeAdd(set, end, tail);
            return;
        }
        if (range->start < start) range->end = start;
        else range->start = end;
        index++;
    }
}

static int OGRangeContains(const OGQUICRangeSet *set, uint64_t value)
{
    for (size_t i = 0; i < set->count; i++)
        if (value >= set->ranges[i].start && value < set->ranges[i].end) return 1;
    return 0;
}

static void OGRangeFree(OGQUICRangeSet *set)
{
    free(set->ranges);
    memset(set, 0, sizeof(*set));
}

static size_t OGVarintLength(uint64_t value)
{
    return value < 64 ? 1 : value < 16384 ? 2 : value < 1073741824 ? 4 : 8;
}

static size_t OGVarintWrite(uint8_t *out, uint64_t value)
{
    size_t length = OGVarintLength(value);
    uint8_t prefix = length == 1 ? 0 : length == 2 ? 0x40 : length == 4 ? 0x80 : 0xc0;
    for (size_t i = 0; i < length; i++) out[i] = (uint8_t)(value >> (8 * (length - 1 - i)));
    out[0] |= prefix;
    return length;
}

static int OGVarintRead(const uint8_t *bytes, size_t length, size_t *offset, uint64_t *value)
{
    size_t size;
    if (*offset >= length) return 0;
    size = (size_t)1 << (bytes[*offset] >> 6);
    if (*offset + size > length) return 0;
    *value = bytes[*offset] & 0x3f;
    for (size_t i = 1; i < size; i++) *value = (*value << 8) | bytes[*offset + i];
    *offset += size;
    return 1;
}

static void OGKeysFree(OGQUICKeys *keys)
{
    if (keys->aead) EVP_CIPHER_CTX_free(keys->aead);
    crypto_wipe(keys, sizeof(*keys));
}

static int OGKeysInstall(OGQUICKeys *keys, int cipher, const uint8_t secret[32])
{
    OGKeysFree(keys);
    keys->cipher = cipher;
    keys->keyLength = 32;
    if (cipher == OGQUICCipherAES128GCM) keys->keyLength = 16;
    memcpy(keys->secret, secret, 32);
    OGQUICHKDFExpandLabel(secret, "quic key", NULL, 0, keys->key, keys->keyLength);
    OGQUICHKDFExpandLabel(secret, "quic iv", NULL, 0, keys->iv, 12);
    OGQUICHKDFExpandLabel(secret, "quic hp", NULL, 0, keys->hp, keys->keyLength);
    if (cipher == OGQUICCipherAES128GCM) {
        keys->aead = EVP_CIPHER_CTX_new();
        if (!keys->aead || EVP_CipherInit_ex(keys->aead, EVP_aes_128_gcm(), NULL, NULL, NULL, 1) != 1 ||
            EVP_CIPHER_CTX_ctrl(keys->aead, EVP_CTRL_GCM_SET_IVLEN, 12, NULL) != 1 ||
            EVP_CipherInit_ex(keys->aead, NULL, NULL, keys->key, NULL, -1) != 1) return 0;
        AES_set_encrypt_key(keys->hp, 128, &keys->hpSchedule);
    }
    keys->ready = 1;
    return 1;
}

static int OGKeysUpdate(OGQUICKeys *next, const OGQUICKeys *current)
{
    uint8_t secret[32];
    OGQUICHKDFExpandLabel(current->secret, "quic ku", NULL, 0, secret, 32);
    memset(next, 0, sizeof(*next));
    if (!OGKeysInstall(next, current->cipher, secret)) return 0;
    memcpy(next->hp, current->hp, sizeof(next->hp));
    if (current->cipher == OGQUICCipherAES128GCM) AES_set_encrypt_key(next->hp, 128, &next->hpSchedule);
    crypto_wipe(secret, sizeof(secret));
    return 1;
}

static void OGKeysNonce(const OGQUICKeys *keys, uint64_t number, uint8_t nonce[12])
{
    memcpy(nonce, keys->iv, 12);
    for (int i = 0; i < 8; i++) nonce[11 - i] ^= (uint8_t)(number >> (8 * i));
}

static int OGKeysSeal(OGQUICKeys *keys, uint64_t number, const uint8_t *header, size_t headerLength, uint8_t *payload, size_t length)
{
    uint8_t nonce[12];
    int written = 0;
    OGKeysNonce(keys, number, nonce);
    if (keys->cipher == OGQUICCipherChaCha20Poly1305) {
        crypto_aead_ctx context;
        crypto_aead_init_ietf(&context, keys->key, nonce);
        crypto_aead_write(&context, payload, payload + length, header, headerLength, payload, length);
        crypto_wipe(&context, sizeof(context));
        return 1;
    }
    return EVP_CipherInit_ex(keys->aead, NULL, NULL, NULL, nonce, 1) == 1 &&
        EVP_CipherUpdate(keys->aead, NULL, &written, header, (int)headerLength) == 1 &&
        (!length || EVP_CipherUpdate(keys->aead, payload, &written, payload, (int)length) == 1) &&
        EVP_CipherFinal_ex(keys->aead, payload + length, &written) == 1 &&
        EVP_CIPHER_CTX_ctrl(keys->aead, EVP_CTRL_GCM_GET_TAG, OGQUICTagLength, payload + length) == 1;
}

static int OGKeysOpen(OGQUICKeys *keys, uint64_t number, const uint8_t *header, size_t headerLength, uint8_t *payload, size_t length)
{
    uint8_t nonce[12];
    int written = 0;
    size_t body;
    if (length < OGQUICTagLength) return 0;
    body = length - OGQUICTagLength;
    OGKeysNonce(keys, number, nonce);
    if (keys->cipher == OGQUICCipherChaCha20Poly1305) {
        crypto_aead_ctx context;
        int result;
        crypto_aead_init_ietf(&context, keys->key, nonce);
        result = crypto_aead_read(&context, payload, payload + body, header, headerLength, payload, body);
        crypto_wipe(&context, sizeof(context));
        return result == 0;
    }
    return EVP_CipherInit_ex(keys->aead, NULL, NULL, NULL, nonce, 0) == 1 &&
        EVP_CipherUpdate(keys->aead, NULL, &written, header, (int)headerLength) == 1 &&
        (!body || EVP_CipherUpdate(keys->aead, payload, &written, payload, (int)body) == 1) &&
        EVP_CIPHER_CTX_ctrl(keys->aead, EVP_CTRL_GCM_SET_TAG, OGQUICTagLength, payload + body) == 1 &&
        EVP_CipherFinal_ex(keys->aead, payload + body, &written) == 1;
}

static void OGKeysMask(const OGQUICKeys *keys, const uint8_t sample[16], uint8_t mask[5])
{
    if (keys->cipher == OGQUICCipherChaCha20Poly1305) {
        static const uint8_t zero[5];
        uint32_t counter = (uint32_t)sample[0] | ((uint32_t)sample[1] << 8) | ((uint32_t)sample[2] << 16) | ((uint32_t)sample[3] << 24);
        crypto_chacha20_ietf(mask, zero, 5, keys->hp, sample + 4, counter);
        return;
    }
    {
        uint8_t block[16];
        AES_encrypt(sample, block, &keys->hpSchedule);
        memcpy(mask, block, 5);
    }
}

static void OGConnectionFail(OGQUICConnection *connection, const char *error)
{
    if (connection->state == OGQUICStateClosed) return;
    connection->state = OGQUICStateClosed;
    connection->error = error;
}

static int OGInstallInitialKeys(OGQUICConnection *connection)
{
    static const uint8_t salt[20] = {
        0x38, 0x76, 0x2c, 0xf7, 0xf5, 0x59, 0x34, 0xb3, 0x4d, 0x17, 0x9a, 0xe6, 0xa4, 0xc8, 0x0c, 0xad, 0xcc, 0xbb, 0x7f, 0x0a
    };
    uint8_t initial[32], client[32], server[32];
    OGQUICSpace *space = &connection->spaces[OGQUICSpaceInitial];
    int ok;
    OGQUICHKDFExtract(salt, sizeof(salt), connection->destinationID, connection->destinationIDLength, initial);
    OGQUICHKDFExpandLabel(initial, "client in", NULL, 0, client, 32);
    OGQUICHKDFExpandLabel(initial, "server in", NULL, 0, server, 32);
    ok = OGKeysInstall(&space->send, OGQUICCipherAES128GCM, client) && OGKeysInstall(&space->receive, OGQUICCipherAES128GCM, server);
    crypto_wipe(initial, sizeof(initial));
    crypto_wipe(client, sizeof(client));
    crypto_wipe(server, sizeof(server));
    return ok;
}

static size_t OGWriteTransportParameter(uint8_t *out, uint64_t id, uint64_t value)
{
    size_t offset = OGVarintWrite(out, id);
    offset += OGVarintWrite(out + offset, OGVarintLength(value));
    offset += OGVarintWrite(out + offset, value);
    return offset;
}

OGQUICConnection *OGQUICConnectionCreate(const OGQUICOptions *options, uint64_t now)
{
    OGQUICConnection *connection = calloc(1, sizeof(*connection));
    OGQUICTLSOptions tlsOptions;
    uint8_t parameters[256];
    size_t length = 0;
    if (!connection) return NULL;
    connection->options = *options;
    if (!connection->options.idleTimeout) connection->options.idleTimeout = 30000;
    connection->sourceIDLength = options->connectionIDLength && options->connectionIDLength <= sizeof(connection->sourceID)
        ? options->connectionIDLength : OGQUICConnectionIDLength;
    OGQUICRandom(connection->sourceID, connection->sourceIDLength);
    OGQUICRandom(connection->destinationID, OGQUICConnectionIDLength);
    connection->destinationIDLength = OGQUICConnectionIDLength;
    memcpy(connection->originalDestinationID, connection->destinationID, OGQUICConnectionIDLength);
    connection->congestionWindow = OGQUICInitialWindow;
    connection->slowStartThreshold = UINT64_MAX;
    connection->smoothedRTT = 333;
    connection->rttVariance = 166;
    connection->localMaxData = OGQUICConnectionWindow;
    connection->peerMaxAckDelay = 25;
    connection->peerAckDelayExponent = 3;
    connection->lastReceived = now;
    connection->lastSent = now;
    length += OGWriteTransportParameter(parameters + length, 0x01, connection->options.idleTimeout);
    length += OGWriteTransportParameter(parameters + length, 0x03, 1500);
    length += OGWriteTransportParameter(parameters + length, 0x04, OGQUICConnectionWindow);
    length += OGWriteTransportParameter(parameters + length, 0x05, OGQUICStreamWindow);
    length += OGWriteTransportParameter(parameters + length, 0x06, OGQUICStreamWindow);
    length += OGWriteTransportParameter(parameters + length, 0x07, OGQUICStreamWindow);
    length += OGWriteTransportParameter(parameters + length, 0x08, 16);
    length += OGWriteTransportParameter(parameters + length, 0x09, 16);
    length += OGWriteTransportParameter(parameters + length, 0x0e, 2);
    length += OGVarintWrite(parameters + length, 0x0f);
    length += OGVarintWrite(parameters + length, connection->sourceIDLength);
    memcpy(parameters + length, connection->sourceID, connection->sourceIDLength);
    length += connection->sourceIDLength;
    if (options->enableDatagrams) length += OGWriteTransportParameter(parameters + length, 0x20, 65535);
    memset(&tlsOptions, 0, sizeof(tlsOptions));
    tlsOptions.serverName = options->serverName;
    tlsOptions.alpn = options->alpn;
    tlsOptions.insecure = options->insecure;
    tlsOptions.pinnedCertificateHash = options->pinnedCertificateHash;
    tlsOptions.rememberedCertificateHash = options->rememberedCertificateHash;
    tlsOptions.trustedCertificates = options->trustedCertificates;
    tlsOptions.transportParameters = parameters;
    tlsOptions.transportParametersLength = length;
    tlsOptions.clientKey = options->clientKey;
    tlsOptions.clientCertificate = options->clientCertificate;
    tlsOptions.clientCertificateLength = options->clientCertificateLength;
    tlsOptions.peerPublicKey = options->peerPublicKey;
    tlsOptions.peerPublicKeyLength = options->peerPublicKeyLength;
    tlsOptions.offerSecp256r1 = options->offerSecp256r1;
    connection->tls = OGQUICTLSCreate(&tlsOptions);
    if (!connection->tls || !OGInstallInitialKeys(connection) || !OGQUICTLSStart(connection->tls)) {
        OGQUICConnectionDestroy(connection);
        return NULL;
    }
    OGInstallTLSKeys(connection);
    connection->options.serverName = NULL;
    connection->options.alpn = NULL;
    connection->options.pinnedCertificateHash = NULL;
    connection->options.trustedCertificates = NULL;
    connection->options.clientKey = NULL;
    connection->options.clientCertificate = NULL;
    connection->options.peerPublicKey = NULL;
    return connection;
}

static void OGSendBufferFree(OGQUICSendBuffer *buffer)
{
    OGQUICBufferFree(&buffer->data);
    OGRangeFree(&buffer->acked);
    OGRangeFree(&buffer->lost);
}

static void OGReceiveBufferFree(OGQUICReceiveBuffer *buffer)
{
    OGQUICBufferFree(&buffer->data);
    OGRangeFree(&buffer->received);
}

static void OGSentPacketsFree(OGQUICSentPacket *packet)
{
    while (packet) {
        OGQUICSentPacket *next = packet->next;
        free(packet);
        packet = next;
    }
}

static void OGDatagramsFree(OGQUICDatagram *datagram)
{
    while (datagram) {
        OGQUICDatagram *next = datagram->next;
        free(datagram);
        datagram = next;
    }
}

void OGQUICConnectionDestroy(OGQUICConnection *connection)
{
    if (!connection) return;
    for (int i = 0; i < OGQUICSpaceCount; i++) {
        OGQUICSpace *space = &connection->spaces[i];
        OGKeysFree(&space->send);
        OGKeysFree(&space->receive);
        OGRangeFree(&space->received);
        OGSentPacketsFree(space->sent);
        OGSendBufferFree(&space->cryptoSend);
        OGReceiveBufferFree(&space->cryptoReceive);
    }
    while (connection->streams) {
        OGQUICStream *next = connection->streams->next;
        OGSendBufferFree(&connection->streams->send);
        OGReceiveBufferFree(&connection->streams->receive);
        free(connection->streams);
        connection->streams = next;
    }
    OGDatagramsFree(connection->datagramsOut);
    OGDatagramsFree(connection->datagramsIn);
    OGQUICTLSDestroy(connection->tls);
    free(connection->token);
    free(connection);
}

static uint64_t OGSendBufferEnd(const OGQUICSendBuffer *buffer)
{
    return buffer->base + buffer->data.length;
}

static int OGSendBufferPending(const OGQUICSendBuffer *buffer, uint64_t limit)
{
    if (buffer->lost.count) return 1;
    if (buffer->sent < OGSendBufferEnd(buffer) && buffer->sent < limit) return 1;
    return buffer->fin && !buffer->finAcked && (!buffer->finSent || buffer->finLost) && buffer->sent == OGSendBufferEnd(buffer);
}

static int OGSendBufferNext(OGQUICSendBuffer *buffer, uint64_t limit, size_t maximum, uint64_t *offset, size_t *length, int *fin, int *fresh)
{
    uint64_t end = OGSendBufferEnd(buffer);
    *fresh = 0;
    *fin = 0;
    if (buffer->lost.count) {
        OGQUICRange range = buffer->lost.ranges[0];
        if (range.start < buffer->base) range.start = buffer->base;
        *offset = range.start;
        *length = range.end - range.start > maximum ? maximum : (size_t)(range.end - range.start);
        OGRangeSubtract(&buffer->lost, range.start, range.start + *length);
        if (!*length) return 0;
    } else if (buffer->sent < end && buffer->sent < limit) {
        uint64_t available = (end < limit ? end : limit) - buffer->sent;
        *offset = buffer->sent;
        *length = available > maximum ? maximum : (size_t)available;
        buffer->sent += *length;
        *fresh = 1;
    } else if (buffer->fin && !buffer->finAcked && (!buffer->finSent || buffer->finLost) && buffer->sent == end) {
        *offset = end;
        *length = 0;
    } else {
        return 0;
    }
    if (buffer->fin && *offset + *length == end && buffer->sent == end && !buffer->finAcked && (!buffer->finSent || buffer->finLost)) {
        *fin = 1;
        buffer->finSent = 1;
        buffer->finLost = 0;
    }
    return 1;
}

static void OGSendBufferAcked(OGQUICSendBuffer *buffer, uint64_t offset, uint64_t length, int fin)
{
    OGRangeAdd(&buffer->acked, offset, offset + length);
    OGRangeSubtract(&buffer->lost, offset, offset + length);
    if (fin) buffer->finAcked = 1;
    while (buffer->acked.count && buffer->acked.ranges[0].start <= buffer->base) {
        uint64_t end = buffer->acked.ranges[0].end;
        if (end > buffer->base) {
            OGQUICBufferConsume(&buffer->data, (size_t)(end - buffer->base));
            buffer->base = end;
        }
        memmove(buffer->acked.ranges, buffer->acked.ranges + 1, (buffer->acked.count - 1) * sizeof(OGQUICRange));
        buffer->acked.count--;
    }
}

static void OGSendBufferLost(OGQUICSendBuffer *buffer, uint64_t offset, uint64_t length, int fin)
{
    uint64_t start = offset < buffer->base ? buffer->base : offset;
    uint64_t end = offset + length;
    if (start < end) {
        OGRangeAdd(&buffer->lost, start, end);
        for (size_t i = 0; i < buffer->acked.count; i++) OGRangeSubtract(&buffer->lost, buffer->acked.ranges[i].start, buffer->acked.ranges[i].end);
    }
    if (fin && !buffer->finAcked) buffer->finLost = 1;
}

static int OGReceiveBufferInsert(OGQUICReceiveBuffer *buffer, uint64_t offset, const uint8_t *bytes, size_t length)
{
    uint64_t end = offset + length;
    size_t needed;
    if (end <= buffer->readOffset) return 1;
    if (offset < buffer->readOffset) {
        bytes += buffer->readOffset - offset;
        length -= (size_t)(buffer->readOffset - offset);
        offset = buffer->readOffset;
    }
    needed = (size_t)(end - buffer->readOffset);
    if (needed > buffer->data.length) {
        size_t old = buffer->data.length;
        if (needed > buffer->data.capacity) {
            size_t capacity = buffer->data.capacity ? buffer->data.capacity : 4096;
            uint8_t *data;
            while (capacity < needed) capacity *= 2;
            data = realloc(buffer->data.data, capacity);
            if (!data) return 0;
            buffer->data.data = data;
            buffer->data.capacity = capacity;
        }
        memset(buffer->data.data + old, 0, needed - old);
        buffer->data.length = needed;
    }
    memcpy(buffer->data.data + (offset - buffer->readOffset), bytes, length);
    return OGRangeAdd(&buffer->received, offset, end);
}

static size_t OGReceiveBufferReadable(const OGQUICReceiveBuffer *buffer)
{
    if (!buffer->received.count || buffer->received.ranges[0].start > buffer->readOffset) return 0;
    return (size_t)(buffer->received.ranges[0].end - buffer->readOffset);
}

static size_t OGReceiveBufferRead(OGQUICReceiveBuffer *buffer, uint8_t *out, size_t capacity)
{
    size_t length = OGReceiveBufferReadable(buffer);
    if (length > capacity) length = capacity;
    if (!length) return 0;
    if (out) memcpy(out, buffer->data.data, length);
    OGQUICBufferConsume(&buffer->data, length);
    buffer->readOffset += length;
    OGRangeSubtract(&buffer->received, 0, buffer->readOffset);
    return length;
}

static OGQUICStream *OGStreamFind(OGQUICConnection *connection, int64_t id)
{
    for (OGQUICStream *stream = connection->streams; stream; stream = stream->next)
        if (stream->id == id) return stream;
    return NULL;
}

static OGQUICStream *OGStreamCreate(OGQUICConnection *connection, int64_t id)
{
    OGQUICStream *stream = calloc(1, sizeof(*stream));
    int local = (id & 1) == 0;
    int unidirectional = (id & 2) != 0;
    if (!stream) return NULL;
    stream->id = id;
    stream->receiveLimit = OGQUICStreamWindow;
    stream->sendLimit = local ? (unidirectional ? connection->peerStreamDataUni : connection->peerStreamDataBidiRemote) : 0;
    stream->accepted = local;
    stream->next = connection->streams;
    connection->streams = stream;
    return stream;
}

static void OGStreamRemove(OGQUICConnection *connection, OGQUICStream *stream)
{
    OGQUICStream **link = &connection->streams;
    while (*link && *link != stream) link = &(*link)->next;
    if (!*link) return;
    *link = stream->next;
    OGSendBufferFree(&stream->send);
    OGReceiveBufferFree(&stream->receive);
    free(stream);
}

static void OGStreamCollect(OGQUICConnection *connection, OGQUICStream *stream)
{
    int local = (stream->id & 1) == 0;
    int unidirectional = (stream->id & 2) != 0;
    int sendDone = (unidirectional && !local) || (stream->send.fin && stream->send.finAcked && !stream->send.data.length);
    int receiveDone = (unidirectional && local) || stream->resetReceived == 2 ||
        (stream->receive.hasFinal && stream->receive.readOffset == stream->receive.finalOffset);
    if (sendDone && receiveDone && !stream->resetPending && !stream->stopPending && !stream->maxStreamDataPending) OGStreamRemove(connection, stream);
}

static void OGHandleTransportParameters(OGQUICConnection *connection)
{
    size_t length = 0, offset = 0;
    const uint8_t *parameters = OGQUICTLSPeerTransportParameters(connection->tls, &length);
    while (parameters && offset < length) {
        uint64_t id, size, value = 0;
        size_t valueOffset;
        if (!OGVarintRead(parameters, length, &offset, &id) || !OGVarintRead(parameters, length, &offset, &size) || offset + size > length) return;
        valueOffset = offset;
        if (id != 0x00 && id != 0x02 && id != 0x0d && id != 0x0f && id != 0x10) OGVarintRead(parameters, offset + (size_t)size, &valueOffset, &value);
        switch (id) {
            case 0x01: connection->peerIdleTimeout = value; break;
            case 0x04: connection->peerMaxData = value; break;
            case 0x06: connection->peerStreamDataBidiRemote = value; break;
            case 0x07: connection->peerStreamDataUni = value; break;
            case 0x08: connection->peerMaxStreamsBidi = value; break;
            case 0x09: connection->peerMaxStreamsUni = value; break;
            case 0x0a: connection->peerAckDelayExponent = value; break;
            case 0x0b: connection->peerMaxAckDelay = value; break;
            case 0x20: connection->peerMaxDatagram = (size_t)value; break;
            default: break;
        }
        offset += (size_t)size;
    }
}

static void OGInstallTLSKeys(OGQUICConnection *connection)
{
    for (int level = OGQUICLevelHandshake; level <= OGQUICLevelApplication; level++) {
        OGQUICSpace *space = &connection->spaces[level];
        uint8_t client[32], server[32];
        if (space->send.ready || !OGQUICTLSSecrets(connection->tls, level, client, server)) continue;
        if (!OGKeysInstall(&space->send, OGQUICTLSCipher(connection->tls), client) ||
            !OGKeysInstall(&space->receive, OGQUICTLSCipher(connection->tls), server)) OGConnectionFail(connection, "key installation failed");
        crypto_wipe(client, sizeof(client));
        crypto_wipe(server, sizeof(server));
    }
    for (int level = 0; level < OGQUICLevelCount; level++) {
        OGQUICBuffer *output = OGQUICTLSOutput(connection->tls, level);
        if (output && output->length) {
            OGQUICBufferAppend(&connection->spaces[level].cryptoSend.data, output->data, output->length);
            output->length = 0;
        }
    }
    if (OGQUICTLSComplete(connection->tls) && !connection->handshakeComplete) {
        connection->handshakeComplete = 1;
        OGHandleTransportParameters(connection);
        for (OGQUICStream *stream = connection->streams; stream; stream = stream->next) {
            int unidirectional = (stream->id & 2) != 0;
            if ((stream->id & 1) == 0) stream->sendLimit = unidirectional ? connection->peerStreamDataUni : connection->peerStreamDataBidiRemote;
        }
        connection->state = OGQUICStateEstablished;
    }
}

static void OGDiscardSpace(OGQUICConnection *connection, int index)
{
    OGQUICSpace *space = &connection->spaces[index];
    if (space->discarded) return;
    for (OGQUICSentPacket *packet = space->sent; packet; packet = packet->next)
        if (packet->ackEliciting && connection->bytesInFlight >= packet->size) connection->bytesInFlight -= packet->size;
    OGSentPacketsFree(space->sent);
    space->sent = NULL;
    OGKeysFree(&space->send);
    OGKeysFree(&space->receive);
    space->ackPending = 0;
    space->discarded = 1;
    space->lossTime = 0;
    connection->ptoCount = 0;
}

static void OGFrameAcked(OGQUICConnection *connection, OGQUICSpace *space, const OGQUICSentFrame *frame)
{
    OGQUICStream *stream;
    switch (frame->type) {
        case OGQUICFrameCrypto:
            OGSendBufferAcked(&space->cryptoSend, frame->offset, frame->length, 0);
            break;
        case OGQUICFrameStream:
            stream = OGStreamFind(connection, frame->stream);
            if (stream) {
                OGSendBufferAcked(&stream->send, frame->offset, frame->length, frame->fin);
                OGStreamCollect(connection, stream);
            }
            break;
        case OGQUICFrameResetStream:
            stream = OGStreamFind(connection, frame->stream);
            if (stream && stream->resetPending == 3) {
                stream->resetPending = 0;
                stream->send.finAcked = 1;
                stream->send.fin = 1;
                OGQUICBufferFree(&stream->send.data);
                OGStreamCollect(connection, stream);
            }
            break;
        default:
            break;
    }
}

static void OGFrameLost(OGQUICConnection *connection, OGQUICSpace *space, const OGQUICSentFrame *frame)
{
    OGQUICStream *stream;
    switch (frame->type) {
        case OGQUICFrameCrypto:
            OGSendBufferLost(&space->cryptoSend, frame->offset, frame->length, 0);
            break;
        case OGQUICFrameStream:
            stream = OGStreamFind(connection, frame->stream);
            if (stream && stream->resetPending == 0) OGSendBufferLost(&stream->send, frame->offset, frame->length, frame->fin);
            break;
        case OGQUICFrameMaxData:
            connection->maxDataPending = 1;
            break;
        case OGQUICFrameMaxStreamData:
            stream = OGStreamFind(connection, frame->stream);
            if (stream) stream->maxStreamDataPending = 1;
            break;
        case OGQUICFrameResetStream:
            stream = OGStreamFind(connection, frame->stream);
            if (stream && stream->resetPending == 3) stream->resetPending = 1;
            break;
        case OGQUICFrameStopSending:
            stream = OGStreamFind(connection, frame->stream);
            if (stream && !stream->resetReceived) stream->stopPending = 1;
            break;
        default:
            break;
    }
}

static void OGUpdateRTT(OGQUICConnection *connection, uint64_t sample, uint64_t ackDelay)
{
    connection->latestRTT = sample;
    if (!connection->hasRTTSample) {
        connection->hasRTTSample = 1;
        connection->minRTT = sample;
        connection->smoothedRTT = sample;
        connection->rttVariance = sample / 2;
        return;
    }
    if (sample < connection->minRTT) connection->minRTT = sample;
    if (ackDelay > connection->peerMaxAckDelay) ackDelay = connection->peerMaxAckDelay;
    if (sample >= connection->minRTT + ackDelay) sample -= ackDelay;
    {
        uint64_t difference = connection->smoothedRTT > sample ? connection->smoothedRTT - sample : sample - connection->smoothedRTT;
        connection->rttVariance = (3 * connection->rttVariance + difference) / 4;
        connection->smoothedRTT = (7 * connection->smoothedRTT + sample) / 8;
    }
}

static void OGPacketAcked(OGQUICConnection *connection, OGQUICSentPacket *packet)
{
    if (!packet->ackEliciting) return;
    if (connection->bytesInFlight >= packet->size) connection->bytesInFlight -= packet->size;
    else connection->bytesInFlight = 0;
    if (packet->time <= connection->recoveryStart) return;
    if (connection->congestionWindow < connection->slowStartThreshold) connection->congestionWindow += packet->size;
    else connection->congestionWindow += OGQUICDatagramLimit * packet->size / connection->congestionWindow;
}

static void OGPacketLost(OGQUICConnection *connection, OGQUICSpace *space, OGQUICSentPacket *packet, uint64_t now)
{
    for (size_t i = 0; i < packet->frameCount; i++) OGFrameLost(connection, space, &packet->frames[i]);
    if (!packet->ackEliciting) return;
    if (connection->bytesInFlight >= packet->size) connection->bytesInFlight -= packet->size;
    else connection->bytesInFlight = 0;
    if (packet->time > connection->recoveryStart) {
        connection->recoveryStart = now;
        connection->congestionWindow /= 2;
        if (connection->congestionWindow < OGQUICMinimumWindow) connection->congestionWindow = OGQUICMinimumWindow;
        connection->slowStartThreshold = connection->congestionWindow;
    }
}

static void OGDetectLoss(OGQUICConnection *connection, OGQUICSpace *space, uint64_t now)
{
    uint64_t base = connection->latestRTT > connection->smoothedRTT ? connection->latestRTT : connection->smoothedRTT;
    uint64_t delay = base * 9 / 8;
    OGQUICSentPacket **link = &space->sent;
    if (delay < 1) delay = 1;
    space->lossTime = 0;
    if (!space->hasLargestAcked) return;
    while (*link) {
        OGQUICSentPacket *packet = *link;
        if (packet->number > space->largestAcked) {
            link = &packet->next;
            continue;
        }
        if (packet->time + delay <= now || space->largestAcked >= packet->number + 3) {
            *link = packet->next;
            OGPacketLost(connection, space, packet, now);
            free(packet);
            continue;
        }
        if (!space->lossTime || packet->time + delay < space->lossTime) space->lossTime = packet->time + delay;
        link = &packet->next;
    }
}

static int OGHandleAck(OGQUICConnection *connection, OGQUICSpace *space, const uint8_t *payload, size_t length, size_t *offset, int ecn, uint64_t now)
{
    uint64_t largest, delay, rangeCount, firstRange, smallest;
    OGQUICRangeSet acked = {0};
    OGQUICSentPacket **link = &space->sent;
    int newlyAcked = 0;
    uint64_t newestTime = 0;
    int largestNewlyAcked = 0;
    if (!OGVarintRead(payload, length, offset, &largest) || !OGVarintRead(payload, length, offset, &delay) ||
        !OGVarintRead(payload, length, offset, &rangeCount) || !OGVarintRead(payload, length, offset, &firstRange) || firstRange > largest) return 0;
    smallest = largest - firstRange;
    OGRangeAdd(&acked, smallest, largest + 1);
    for (uint64_t i = 0; i < rangeCount; i++) {
        uint64_t gap, range;
        if (!OGVarintRead(payload, length, offset, &gap) || !OGVarintRead(payload, length, offset, &range) || smallest < gap + 2) {
            OGRangeFree(&acked);
            return 0;
        }
        largest = smallest - gap - 2;
        if (range > largest) {
            OGRangeFree(&acked);
            return 0;
        }
        smallest = largest - range;
        OGRangeAdd(&acked, smallest, largest + 1);
    }
    if (ecn) {
        uint64_t count;
        for (int i = 0; i < 3; i++) if (!OGVarintRead(payload, length, offset, &count)) {
            OGRangeFree(&acked);
            return 0;
        }
    }
    largest = acked.ranges[acked.count - 1].end - 1;
    if (largest >= space->nextNumber) {
        OGRangeFree(&acked);
        return 0;
    }
    while (*link) {
        OGQUICSentPacket *packet = *link;
        if (!OGRangeContains(&acked, packet->number)) {
            link = &packet->next;
            continue;
        }
        *link = packet->next;
        if (packet->number == largest) {
            largestNewlyAcked = packet->ackEliciting;
            newestTime = packet->time;
        }
        for (size_t i = 0; i < packet->frameCount; i++) OGFrameAcked(connection, space, &packet->frames[i]);
        OGPacketAcked(connection, packet);
        free(packet);
        newlyAcked = 1;
    }
    OGRangeFree(&acked);
    if (!space->hasLargestAcked || largest > space->largestAcked) {
        space->hasLargestAcked = 1;
        space->largestAcked = largest;
    }
    if (largestNewlyAcked && now >= newestTime) {
        uint64_t ackDelay = space == &connection->spaces[OGQUICSpaceApplication] ? (delay << connection->peerAckDelayExponent) / 1000 : 0;
        OGUpdateRTT(connection, now - newestTime, ackDelay);
    }
    if (newlyAcked) {
        connection->ptoCount = 0;
        OGDetectLoss(connection, space, now);
    }
    return 1;
}

static void OGDeliverCrypto(OGQUICConnection *connection, int level)
{
    OGQUICSpace *space = &connection->spaces[level];
    uint8_t buffer[4096];
    size_t length;
    while ((length = OGReceiveBufferRead(&space->cryptoReceive, buffer, sizeof(buffer))) > 0) {
        if (!OGQUICTLSReceive(connection->tls, level, buffer, length)) {
            const char *error = OGQUICTLSError(connection->tls);
            snprintf(connection->errorText, sizeof(connection->errorText), "TLS: %s", error ? error : "handshake failed");
            OGConnectionFail(connection, connection->errorText);
            return;
        }
    }
    OGInstallTLSKeys(connection);
}

static int OGHandleStreamFrame(OGQUICConnection *connection, uint64_t type, const uint8_t *payload, size_t length, size_t *offset)
{
    uint64_t id, streamOffset = 0, size;
    OGQUICStream *stream;
    int local, unidirectional;
    uint64_t end;
    if (!OGVarintRead(payload, length, offset, &id)) return 0;
    if ((type & 0x04) && !OGVarintRead(payload, length, offset, &streamOffset)) return 0;
    if (type & 0x02) {
        if (!OGVarintRead(payload, length, offset, &size) || *offset + size > length) return 0;
    } else {
        size = length - *offset;
    }
    local = (id & 1) == 0;
    unidirectional = (id & 2) != 0;
    if (local && unidirectional) return 0;
    stream = OGStreamFind(connection, (int64_t)id);
    if (!stream) {
        if (local) {
            *offset += (size_t)size;
            return 1;
        }
        stream = OGStreamCreate(connection, (int64_t)id);
        if (!stream) return 0;
    }
    if (stream->resetReceived) {
        *offset += (size_t)size;
        return 1;
    }
    end = streamOffset + size;
    if (end > stream->receiveLimit || (stream->receive.hasFinal && end > stream->receive.finalOffset)) return 0;
    if (end > stream->receive.readOffset + stream->receive.data.length && end > stream->receive.readOffset) {
        uint64_t previous = stream->receive.readOffset + stream->receive.data.length;
        uint64_t fresh = end - (previous > streamOffset ? previous : streamOffset);
        connection->receivedData += fresh;
        if (connection->receivedData > connection->localMaxData) return 0;
    }
    if (!OGReceiveBufferInsert(&stream->receive, streamOffset, payload + *offset, (size_t)size)) return 0;
    if (type & 0x01) {
        stream->receive.hasFinal = 1;
        stream->receive.finalOffset = end;
    }
    *offset += (size_t)size;
    return 1;
}

static int OGEnqueueDatagram(OGQUICDatagram **queue, size_t *count, const uint8_t *bytes, size_t length)
{
    OGQUICDatagram *datagram, **link = queue;
    if (count && *count >= OGQUICDatagramQueueLimit) return 1;
    datagram = malloc(sizeof(OGQUICDatagram) + length);
    if (!datagram) return 0;
    datagram->length = length;
    datagram->next = NULL;
    memcpy(datagram->bytes, bytes, length);
    while (*link) link = &(*link)->next;
    *link = datagram;
    if (count) (*count)++;
    return 1;
}

static int OGHandleFrames(OGQUICConnection *connection, int level, const uint8_t *payload, size_t length, uint64_t now, int *ackEliciting)
{
    size_t offset = 0;
    OGQUICSpace *space = &connection->spaces[level];
    while (offset < length) {
        uint64_t type, a, b, c;
        if (!OGVarintRead(payload, length, &offset, &type)) return 0;
        if (type != 0x00 && type != 0x02 && type != 0x03 && type != 0x1c && type != 0x1d) *ackEliciting = 1;
        if (level != OGQUICSpaceApplication && type != 0x00 && type != 0x01 && type != 0x02 && type != 0x03 && type != 0x06 && type != 0x1c) return 0;
        if (type == 0x00 || type == 0x01) continue;
        if (type == 0x02 || type == 0x03) {
            if (!OGHandleAck(connection, space, payload, length, &offset, type == 0x03, now)) return 0;
        } else if (type == 0x04) {
            OGQUICStream *stream;
            if (!OGVarintRead(payload, length, &offset, &a) || !OGVarintRead(payload, length, &offset, &b) || !OGVarintRead(payload, length, &offset, &c)) return 0;
            stream = OGStreamFind(connection, (int64_t)a);
            if (stream && !stream->resetReceived) {
                stream->resetReceived = 1;
                stream->resetError = b;
                OGReceiveBufferFree(&stream->receive);
            }
        } else if (type == 0x05) {
            OGQUICStream *stream;
            if (!OGVarintRead(payload, length, &offset, &a) || !OGVarintRead(payload, length, &offset, &b)) return 0;
            stream = OGStreamFind(connection, (int64_t)a);
            if (stream && !stream->resetPending && !(stream->send.fin && stream->send.finAcked)) {
                stream->resetPending = 1;
                stream->resetError = b;
            }
        } else if (type == 0x06) {
            if (!OGVarintRead(payload, length, &offset, &a) || !OGVarintRead(payload, length, &offset, &b) || offset + b > length) return 0;
            if (!OGReceiveBufferInsert(&space->cryptoReceive, a, payload + offset, (size_t)b)) return 0;
            offset += (size_t)b;
            OGDeliverCrypto(connection, level);
            if (connection->state == OGQUICStateClosed) return 1;
        } else if (type == 0x07) {
            if (!OGVarintRead(payload, length, &offset, &a) || offset + a > length) return 0;
            offset += (size_t)a;
        } else if (type >= 0x08 && type <= 0x0f) {
            if (!OGHandleStreamFrame(connection, type, payload, length, &offset)) return 0;
        } else if (type == 0x10) {
            if (!OGVarintRead(payload, length, &offset, &a)) return 0;
            if (a > connection->peerMaxData) connection->peerMaxData = a;
        } else if (type == 0x11) {
            OGQUICStream *stream;
            if (!OGVarintRead(payload, length, &offset, &a) || !OGVarintRead(payload, length, &offset, &b)) return 0;
            stream = OGStreamFind(connection, (int64_t)a);
            if (stream && b > stream->sendLimit) stream->sendLimit = b;
        } else if (type == 0x12 || type == 0x13) {
            if (!OGVarintRead(payload, length, &offset, &a)) return 0;
            if (type == 0x12 && a > connection->peerMaxStreamsBidi) connection->peerMaxStreamsBidi = a;
            if (type == 0x13 && a > connection->peerMaxStreamsUni) connection->peerMaxStreamsUni = a;
        } else if (type == 0x14 || type == 0x16 || type == 0x17 || type == 0x19) {
            if (!OGVarintRead(payload, length, &offset, &a)) return 0;
        } else if (type == 0x15) {
            if (!OGVarintRead(payload, length, &offset, &a) || !OGVarintRead(payload, length, &offset, &b)) return 0;
        } else if (type == 0x18) {
            if (!OGVarintRead(payload, length, &offset, &a) || !OGVarintRead(payload, length, &offset, &b) || offset >= length) return 0;
            c = payload[offset++];
            if (offset + c + 16 > length) return 0;
            offset += (size_t)c + 16;
        } else if (type == 0x1a) {
            if (offset + 8 > length) return 0;
            memcpy(connection->pathResponse, payload + offset, 8);
            connection->pathResponsePending = 1;
            offset += 8;
        } else if (type == 0x1b) {
            if (offset + 8 > length) return 0;
            offset += 8;
        } else if (type == 0x1c || type == 0x1d) {
            if (!OGVarintRead(payload, length, &offset, &a)) return 0;
            if (type == 0x1c && !OGVarintRead(payload, length, &offset, &b)) return 0;
            if (!OGVarintRead(payload, length, &offset, &c) || offset + c > length) return 0;
            snprintf(connection->errorText, sizeof(connection->errorText), "closed by server: 0x%llx %.*s",
                     (unsigned long long)a, (int)(c > 100 ? 100 : c), (const char *)payload + offset);
            connection->peerClosed = 1;
            connection->peerCloseError = a;
            OGConnectionFail(connection, connection->errorText);
            return 1;
        } else if (type == 0x1e) {
            connection->handshakeConfirmed = 1;
            OGDiscardSpace(connection, OGQUICSpaceHandshake);
        } else if (type == 0x30 || type == 0x31) {
            uint64_t size = length - offset;
            if (type == 0x31 && (!OGVarintRead(payload, length, &offset, &size) || offset + size > length)) return 0;
            if (!connection->options.enableDatagrams) return 0;
            if (size && !OGEnqueueDatagram(&connection->datagramsIn, &connection->datagramsInCount, payload + offset, (size_t)size)) return 0;
            offset += (size_t)size;
        } else {
            return 0;
        }
    }
    return 1;
}

static uint64_t OGDecodePacketNumber(uint64_t largest, int hasLargest, uint64_t truncated, size_t bits)
{
    uint64_t expected = hasLargest ? largest + 1 : 0;
    uint64_t window = (uint64_t)1 << bits;
    uint64_t half = window / 2;
    uint64_t mask = window - 1;
    uint64_t candidate = (expected & ~mask) | truncated;
    if (candidate + half <= expected && candidate < ((uint64_t)1 << 62) - window) return candidate + window;
    if (candidate > expected + half && candidate >= window) return candidate - window;
    return candidate;
}

static void OGRecordReceived(OGQUICConnection *connection, OGQUICSpace *space, int level, uint64_t number, int ackEliciting, uint64_t now)
{
    OGRangeAdd(&space->received, number, number + 1);
    while (space->received.count > OGQUICReceivedRangeLimit) {
        memmove(space->received.ranges, space->received.ranges + 1, (space->received.count - 1) * sizeof(OGQUICRange));
        space->received.count--;
    }
    if (!space->hasReceived || number > space->largestReceived) {
        space->hasReceived = 1;
        space->largestReceived = number;
        space->largestReceivedTime = now;
    }
    if (!ackEliciting) return;
    if (!space->ackPending) space->ackDeadline = now + OGQUICMaxAckDelay;
    space->ackPending = 1;
    if (level != OGQUICSpaceApplication || ++connection->ackElicitingReceived >= 2) space->ackImmediate = 1;
}

static int OGHandleRetry(OGQUICConnection *connection, const uint8_t *packet, size_t length, size_t tokenOffset, const uint8_t *scid, size_t scidLength)
{
    static const uint8_t key[16] = {0xbe, 0x0c, 0x69, 0x0b, 0x9f, 0x66, 0x57, 0x5a, 0x1d, 0x76, 0x6b, 0x54, 0xe3, 0x68, 0xc8, 0x4e};
    static const uint8_t nonce[12] = {0x46, 0x15, 0x99, 0xd3, 0x5d, 0x63, 0x2b, 0xf2, 0x23, 0x98, 0x25, 0xbb};
    uint8_t pseudo[1 + 20 + 1500], tag[16];
    size_t pseudoLength = 0;
    EVP_CIPHER_CTX *context;
    int written = 0, ok;
    OGQUICSpace *space = &connection->spaces[OGQUICSpaceInitial];
    if (connection->receivedServerPacket || connection->token || length < tokenOffset + 16 || length > 1500 || scidLength > 20) return 1;
    pseudo[pseudoLength++] = (uint8_t)connection->destinationIDLength;
    memcpy(pseudo + pseudoLength, connection->destinationID, connection->destinationIDLength);
    pseudoLength += connection->destinationIDLength;
    memcpy(pseudo + pseudoLength, packet, length - 16);
    pseudoLength += length - 16;
    context = EVP_CIPHER_CTX_new();
    ok = context && EVP_EncryptInit_ex(context, EVP_aes_128_gcm(), NULL, NULL, NULL) == 1 &&
        EVP_CIPHER_CTX_ctrl(context, EVP_CTRL_GCM_SET_IVLEN, 12, NULL) == 1 &&
        EVP_EncryptInit_ex(context, NULL, NULL, key, nonce) == 1 &&
        EVP_EncryptUpdate(context, NULL, &written, pseudo, (int)pseudoLength) == 1 &&
        EVP_EncryptFinal_ex(context, tag, &written) == 1 &&
        EVP_CIPHER_CTX_ctrl(context, EVP_CTRL_GCM_GET_TAG, 16, tag) == 1 &&
        crypto_verify16(tag, packet + length - 16) == 0;
    if (context) EVP_CIPHER_CTX_free(context);
    if (!ok) return 1;
    connection->tokenLength = length - 16 - tokenOffset;
    connection->token = malloc(connection->tokenLength ? connection->tokenLength : 1);
    if (!connection->token) return 0;
    memcpy(connection->token, packet + tokenOffset, connection->tokenLength);
    memcpy(connection->destinationID, scid, scidLength);
    connection->destinationIDLength = scidLength;
    for (OGQUICSentPacket *sent = space->sent; sent; sent = sent->next) {
        for (size_t i = 0; i < sent->frameCount; i++) OGFrameLost(connection, space, &sent->frames[i]);
        if (sent->ackEliciting && connection->bytesInFlight >= sent->size) connection->bytesInFlight -= sent->size;
    }
    OGSentPacketsFree(space->sent);
    space->sent = NULL;
    return OGInstallInitialKeys(connection);
}

static int OGReceivePacket(OGQUICConnection *connection, uint8_t *packet, size_t length, size_t *consumed, uint64_t now)
{
    size_t offset = 1, pnOffset, packetEnd, pnLength;
    int level, longHeader = (packet[0] & 0x80) != 0, ackEliciting = 0, keyPhase = 0;
    OGQUICSpace *space;
    OGQUICKeys *keys, next;
    uint8_t mask[5], header[64 + 20 + 20 + 32];
    uint64_t truncated = 0, number;
    const uint8_t *scid = NULL;
    size_t scidLength = 0;
    memset(&next, 0, sizeof(next));
    *consumed = length;
    if (longHeader) {
        uint32_t version;
        size_t dcidLength;
        uint64_t tokenLength = 0, payloadLength;
        int type = (packet[0] >> 4) & 3;
        if (length < 7) return 1;
        version = ((uint32_t)packet[1] << 24) | ((uint32_t)packet[2] << 16) | ((uint32_t)packet[3] << 8) | packet[4];
        if (version == 0) {
            OGConnectionFail(connection, "server does not support QUIC v1");
            return 1;
        }
        if (version != 1) return 1;
        offset = 5;
        dcidLength = packet[offset++];
        if (offset + dcidLength + 1 > length) return 1;
        if (dcidLength != connection->sourceIDLength || memcmp(packet + offset, connection->sourceID, dcidLength) != 0) return 1;
        offset += dcidLength;
        scidLength = packet[offset++];
        if (scidLength > 20 || offset + scidLength > length) return 1;
        scid = packet + offset;
        offset += scidLength;
        if (type == 3) return OGHandleRetry(connection, packet, length, offset, scid, scidLength);
        if (type == 0) {
            if (!OGVarintRead(packet, length, &offset, &tokenLength) || offset + tokenLength > length) return 1;
            offset += (size_t)tokenLength;
            level = OGQUICSpaceInitial;
        } else if (type == 2) {
            level = OGQUICSpaceHandshake;
        } else {
            if (!OGVarintRead(packet, length, &offset, &payloadLength) || offset + payloadLength > length) return 1;
            *consumed = offset + (size_t)payloadLength;
            return 1;
        }
        if (!OGVarintRead(packet, length, &offset, &payloadLength) || offset + payloadLength > length) return 1;
        pnOffset = offset;
        packetEnd = offset + (size_t)payloadLength;
        *consumed = packetEnd;
    } else {
        if (length < 1 + connection->sourceIDLength + 4 + 16) return 1;
        if (memcmp(packet + 1, connection->sourceID, connection->sourceIDLength) != 0) return 1;
        level = OGQUICSpaceApplication;
        pnOffset = 1 + connection->sourceIDLength;
        packetEnd = length;
    }
    space = &connection->spaces[level];
    keys = &space->receive;
    if (!keys->ready || space->discarded || packetEnd < pnOffset + 4 + 16 || pnOffset + 4 > sizeof(header)) return 1;
    OGKeysMask(keys, packet + pnOffset + 4, mask);
    {
        uint8_t first = packet[0] ^ (mask[0] & (longHeader ? 0x0f : 0x1f));
        pnLength = (size_t)(first & 3) + 1;
        if (!longHeader) keyPhase = (first >> 2) & 1;
        memcpy(header, packet, pnOffset + pnLength);
        header[0] = first;
        for (size_t i = 0; i < pnLength; i++) {
            header[pnOffset + i] = packet[pnOffset + i] ^ mask[1 + i];
            truncated = (truncated << 8) | header[pnOffset + i];
        }
    }
    number = OGDecodePacketNumber(space->largestReceived, space->hasReceived, truncated, pnLength * 8);
    {
        size_t payloadOffset = pnOffset + pnLength;
        size_t payloadLength = packetEnd - payloadOffset;
        uint8_t *payload = packet + payloadOffset;
        int opened;
        if (level == OGQUICSpaceApplication && keyPhase != connection->keyPhase) {
            if (!OGKeysUpdate(&next, keys)) return 1;
            opened = OGKeysOpen(&next, number, header, payloadOffset, payload, payloadLength);
            if (opened) {
                OGQUICKeys nextSend;
                memset(&nextSend, 0, sizeof(nextSend));
                if (!OGKeysUpdate(&nextSend, &space->send)) {
                    OGKeysFree(&next);
                    return 1;
                }
                OGKeysFree(&space->receive);
                OGKeysFree(&space->send);
                space->receive = next;
                space->send = nextSend;
                connection->keyPhase = keyPhase;
            } else {
                OGKeysFree(&next);
            }
        } else {
            opened = OGKeysOpen(keys, number, header, payloadOffset, payload, payloadLength);
        }
        if (!opened) return 1;
        if (OGRangeContains(&space->received, number)) return 1;
        if (longHeader && !connection->receivedServerPacket) {
            if (scidLength) memcpy(connection->destinationID, scid, scidLength);
            connection->destinationIDLength = scidLength;
            connection->receivedServerPacket = 1;
        }
        connection->lastReceived = now;
        if (!OGHandleFrames(connection, level, payload, payloadLength - OGQUICTagLength, now, &ackEliciting)) {
            if (connection->state != OGQUICStateClosed) {
                OGQUICConnectionClose(connection, 0x0a, "protocol violation");
                connection->error = "server violated the QUIC protocol";
            }
            return 0;
        }
        if (connection->state == OGQUICStateClosed) return 1;
        OGRecordReceived(connection, space, level, number, ackEliciting, now);
        if (level == OGQUICSpaceHandshake) OGDiscardSpace(connection, OGQUICSpaceInitial);
    }
    return 1;
}

int OGQUICConnectionReceive(OGQUICConnection *connection, const uint8_t *datagram, size_t length, uint64_t now)
{
    uint8_t *copy;
    size_t offset = 0;
    if (connection->state == OGQUICStateClosed && !connection->closePending) return 0;
    copy = malloc(length ? length : 1);
    if (!copy) return 0;
    memcpy(copy, datagram, length);
    while (offset < length && connection->state != OGQUICStateClosed) {
        size_t consumed = 0;
        if (!OGReceivePacket(connection, copy + offset, length - offset, &consumed, now)) break;
        if (!consumed) break;
        offset += consumed;
    }
    free(copy);
    return connection->state != OGQUICStateClosed;
}

static uint64_t OGProbeTimeout(const OGQUICConnection *connection, int level)
{
    uint64_t timeout = connection->smoothedRTT + (4 * connection->rttVariance > 1 ? 4 * connection->rttVariance : 1);
    if (level == OGQUICSpaceApplication) timeout += connection->peerMaxAckDelay;
    return timeout << (connection->ptoCount > 8 ? 8 : connection->ptoCount);
}

static int OGSpaceHasAckEliciting(const OGQUICSpace *space)
{
    for (const OGQUICSentPacket *packet = space->sent; packet; packet = packet->next)
        if (packet->ackEliciting) return 1;
    return 0;
}

uint64_t OGQUICConnectionTimeout(const OGQUICConnection *connection)
{
    uint64_t timeout = UINT64_MAX;
    uint64_t idle = connection->options.idleTimeout;
    if (connection->peerIdleTimeout && connection->peerIdleTimeout < idle) idle = connection->peerIdleTimeout;
    if (connection->state == OGQUICStateClosed) return connection->closePending ? 0 : UINT64_MAX;
    timeout = connection->lastReceived + idle;
    if (connection->options.keepAliveInterval && connection->state == OGQUICStateEstablished &&
        connection->lastSent + connection->options.keepAliveInterval < timeout) timeout = connection->lastSent + connection->options.keepAliveInterval;
    for (int i = 0; i < OGQUICSpaceCount; i++) {
        const OGQUICSpace *space = &connection->spaces[i];
        if (space->discarded) continue;
        if (space->lossTime && space->lossTime < timeout) timeout = space->lossTime;
        if (space->ackPending && space->ackDeadline < timeout) timeout = space->ackDeadline;
        if (OGSpaceHasAckEliciting(space) || (i != OGQUICSpaceApplication && !connection->handshakeComplete && space->send.ready)) {
            uint64_t base = space->lastAckElicitingTime ? space->lastAckElicitingTime : connection->lastSent;
            uint64_t probe = base + OGProbeTimeout(connection, i);
            if (probe < timeout) timeout = probe;
        }
    }
    return timeout;
}

void OGQUICConnectionHandleTimeout(OGQUICConnection *connection, uint64_t now)
{
    uint64_t idle = connection->options.idleTimeout;
    if (connection->peerIdleTimeout && connection->peerIdleTimeout < idle) idle = connection->peerIdleTimeout;
    if (connection->state == OGQUICStateClosed) return;
    if (now >= connection->lastReceived + idle) {
        OGConnectionFail(connection, connection->state == OGQUICStateHandshaking ? "QUIC handshake timed out" : "QUIC connection idle timeout");
        return;
    }
    if (connection->options.keepAliveInterval && connection->state == OGQUICStateEstablished &&
        now >= connection->lastSent + connection->options.keepAliveInterval) connection->pingPending = 1;
    for (int i = 0; i < OGQUICSpaceCount; i++) {
        OGQUICSpace *space = &connection->spaces[i];
        if (space->discarded) continue;
        if (space->lossTime && now >= space->lossTime) OGDetectLoss(connection, space, now);
        if (space->ackPending && now >= space->ackDeadline) space->ackImmediate = 1;
        if (OGSpaceHasAckEliciting(space) || (i != OGQUICSpaceApplication && !connection->handshakeComplete && space->send.ready)) {
            uint64_t base = space->lastAckElicitingTime ? space->lastAckElicitingTime : connection->lastSent;
            if (now >= base + OGProbeTimeout(connection, i)) {
                OGQUICSentPacket *packet = space->sent;
                while (packet) {
                    OGQUICSentPacket *nextPacket = packet->next;
                    for (size_t f = 0; f < packet->frameCount; f++) OGFrameLost(connection, space, &packet->frames[f]);
                    if (packet->ackEliciting && connection->bytesInFlight >= packet->size) connection->bytesInFlight -= packet->size;
                    free(packet);
                    packet = nextPacket;
                }
                space->sent = NULL;
                space->probe = 1;
                space->lastAckElicitingTime = now;
                connection->ptoCount++;
            }
        }
    }
}

static int OGConnectionCanSendData(const OGQUICConnection *connection, const OGQUICSpace *space)
{
    return space->probe || connection->bytesInFlight + OGQUICDatagramLimit <= connection->congestionWindow;
}

static int OGSpaceWantsSend(OGQUICConnection *connection, int level)
{
    OGQUICSpace *space = &connection->spaces[level];
    if (!space->send.ready || space->discarded) return 0;
    if (space->ackImmediate || space->probe) return 1;
    if (connection->closePending) return 1;
    if (!OGConnectionCanSendData(connection, space)) return 0;
    if (OGSendBufferPending(&space->cryptoSend, UINT64_MAX)) return 1;
    if (level != OGQUICSpaceApplication || connection->state != OGQUICStateEstablished) return 0;
    if (connection->pingPending || connection->pathResponsePending || connection->maxDataPending || connection->datagramsOut) return 1;
    for (OGQUICStream *stream = connection->streams; stream; stream = stream->next) {
        uint64_t limit = stream->sendLimit;
        uint64_t connectionAvailable = connection->peerMaxData > connection->sentData ? connection->peerMaxData - connection->sentData : 0;
        if (stream->maxStreamDataPending || stream->resetPending == 1 || stream->stopPending) return 1;
        if (stream->resetPending) continue;
        if (stream->send.sent + connectionAvailable < limit) limit = stream->send.sent + connectionAvailable;
        if (OGSendBufferPending(&stream->send, limit)) return 1;
    }
    return 0;
}

static size_t OGWriteAckFrame(OGQUICConnection *connection, OGQUICSpace *space, uint8_t *out, size_t capacity, uint64_t now)
{
    uint8_t frame[16 + OGQUICReceivedRangeLimit * 16];
    size_t length = 0;
    size_t count = space->received.count;
    uint64_t delay = now > space->largestReceivedTime ? (now - space->largestReceivedTime) * 1000 >> 3 : 0;
    const OGQUICRange *top;
    if (!count) return 0;
    if (count > 16) count = 16;
    top = &space->received.ranges[space->received.count - 1];
    frame[length++] = 0x02;
    length += OGVarintWrite(frame + length, top->end - 1);
    length += OGVarintWrite(frame + length, space == &connection->spaces[OGQUICSpaceApplication] ? delay : 0);
    length += OGVarintWrite(frame + length, count - 1);
    length += OGVarintWrite(frame + length, top->end - 1 - top->start);
    for (size_t i = 1; i < count; i++) {
        const OGQUICRange *higher = &space->received.ranges[space->received.count - i];
        const OGQUICRange *lower = &space->received.ranges[space->received.count - i - 1];
        length += OGVarintWrite(frame + length, higher->start - lower->end - 1);
        length += OGVarintWrite(frame + length, lower->end - 1 - lower->start);
    }
    if (length > capacity) return 0;
    memcpy(out, frame, length);
    return length;
}

static int OGRecordFrame(OGQUICSentPacket *packet, uint8_t type, int64_t stream, uint64_t offset, uint64_t length, int fin)
{
    OGQUICSentFrame *frame;
    if (packet->frameCount == OGQUICSentFrameLimit) return 0;
    frame = &packet->frames[packet->frameCount++];
    frame->type = type;
    frame->stream = stream;
    frame->offset = offset;
    frame->length = length;
    frame->fin = (uint8_t)fin;
    return 1;
}

static size_t OGWriteCryptoFrames(OGQUICConnection *connection, OGQUICSpace *space, OGQUICSentPacket *record, uint8_t *out, size_t capacity)
{
    size_t length = 0;
    (void)connection;
    while (capacity - length > 16 && record->frameCount < OGQUICSentFrameLimit) {
        uint64_t offset;
        size_t size;
        int fin, fresh;
        size_t room = capacity - length - 1 - 8 - 4;
        if (!OGSendBufferNext(&space->cryptoSend, UINT64_MAX, room, &offset, &size, &fin, &fresh)) break;
        out[length++] = 0x06;
        length += OGVarintWrite(out + length, offset);
        length += OGVarintWrite(out + length, size);
        memcpy(out + length, space->cryptoSend.data.data + (offset - space->cryptoSend.base), size);
        length += size;
        OGRecordFrame(record, OGQUICFrameCrypto, 0, offset, size, 0);
    }
    return length;
}

static size_t OGWriteApplicationFrames(OGQUICConnection *connection, OGQUICSentPacket *record, uint8_t *out, size_t capacity)
{
    size_t length = 0;
    if (connection->pathResponsePending && capacity - length >= 9) {
        out[length++] = 0x1b;
        memcpy(out + length, connection->pathResponse, 8);
        length += 8;
        connection->pathResponsePending = 0;
    }
    if (connection->maxDataPending && capacity - length >= 9 && record->frameCount < OGQUICSentFrameLimit) {
        out[length++] = 0x10;
        length += OGVarintWrite(out + length, connection->localMaxData);
        OGRecordFrame(record, OGQUICFrameMaxData, 0, 0, 0, 0);
        connection->maxDataPending = 0;
    }
    for (OGQUICStream *stream = connection->streams; stream; stream = stream->next) {
        if (capacity - length < 32 || record->frameCount >= OGQUICSentFrameLimit) break;
        if (stream->maxStreamDataPending) {
            out[length++] = 0x11;
            length += OGVarintWrite(out + length, (uint64_t)stream->id);
            length += OGVarintWrite(out + length, stream->receiveLimit);
            OGRecordFrame(record, OGQUICFrameMaxStreamData, stream->id, 0, 0, 0);
            stream->maxStreamDataPending = 0;
        }
        if (stream->resetPending == 1 && record->frameCount < OGQUICSentFrameLimit) {
            out[length++] = 0x04;
            length += OGVarintWrite(out + length, (uint64_t)stream->id);
            length += OGVarintWrite(out + length, stream->resetError);
            length += OGVarintWrite(out + length, stream->send.sent);
            OGRecordFrame(record, OGQUICFrameResetStream, stream->id, 0, 0, 0);
            stream->resetPending = 3;
        }
        if (stream->stopPending && record->frameCount < OGQUICSentFrameLimit) {
            out[length++] = 0x05;
            length += OGVarintWrite(out + length, (uint64_t)stream->id);
            length += OGVarintWrite(out + length, 0);
            OGRecordFrame(record, OGQUICFrameStopSending, stream->id, 0, 0, 0);
            stream->stopPending = 0;
        }
    }
    while (connection->datagramsOut && connection->peerMaxDatagram) {
        OGQUICDatagram *datagram = connection->datagramsOut;
        size_t needed = 1 + OGVarintLength(datagram->length) + datagram->length;
        if (needed > capacity - length) break;
        out[length++] = 0x31;
        length += OGVarintWrite(out + length, datagram->length);
        memcpy(out + length, datagram->bytes, datagram->length);
        length += datagram->length;
        connection->datagramsOut = datagram->next;
        free(datagram);
    }
    {
        for (OGQUICStream *stream = connection->streams; stream; stream = stream->next) {
            while (capacity - length > 32 && record->frameCount < OGQUICSentFrameLimit && !stream->resetPending) {
                uint64_t offset, limit = stream->sendLimit;
                uint64_t connectionAvailable = connection->peerMaxData > connection->sentData ? connection->peerMaxData - connection->sentData : 0;
                size_t size, room = capacity - length - 1 - 8 - 8 - 2;
                int fin, fresh;
                if (stream->send.sent + connectionAvailable < limit) limit = stream->send.sent + connectionAvailable;
                if (!OGSendBufferNext(&stream->send, limit, room, &offset, &size, &fin, &fresh)) break;
                out[length++] = (uint8_t)(0x08 | 0x04 | 0x02 | (fin ? 0x01 : 0));
                length += OGVarintWrite(out + length, (uint64_t)stream->id);
                length += OGVarintWrite(out + length, offset);
                length += OGVarintWrite(out + length, size);
                if (size) memcpy(out + length, stream->send.data.data + (offset - stream->send.base), size);
                length += size;
                if (fresh) connection->sentData += size;
                OGRecordFrame(record, OGQUICFrameStream, stream->id, offset, size, fin);
            }
        }
    }
    return length;
}

static size_t OGBuildPacket(OGQUICConnection *connection, int level, uint8_t *out, size_t capacity, size_t minimumLength, uint64_t now)
{
    OGQUICSpace *space = &connection->spaces[level];
    OGQUICSentPacket *record;
    uint8_t payload[OGQUICDatagramLimit];
    size_t headerLength = 0, payloadLength = 0, lengthOffset = 0, packetLength, payloadCapacity;
    uint64_t number = space->nextNumber;
    int ackEliciting = 0;
    uint8_t mask[5];
    if (capacity < 64) return 0;
    record = calloc(1, sizeof(*record));
    if (!record) return 0;
    if (level == OGQUICSpaceApplication) {
        out[headerLength++] = (uint8_t)(0x40 | (connection->keyPhase ? 0x04 : 0) | (OGQUICPacketNumberLength - 1));
        memcpy(out + headerLength, connection->destinationID, connection->destinationIDLength);
        headerLength += connection->destinationIDLength;
    } else {
        out[headerLength++] = (uint8_t)(0xc0 | ((level == OGQUICSpaceInitial ? 0 : 2) << 4) | (OGQUICPacketNumberLength - 1));
        out[headerLength++] = 0;
        out[headerLength++] = 0;
        out[headerLength++] = 0;
        out[headerLength++] = 1;
        out[headerLength++] = (uint8_t)connection->destinationIDLength;
        memcpy(out + headerLength, connection->destinationID, connection->destinationIDLength);
        headerLength += connection->destinationIDLength;
        out[headerLength++] = (uint8_t)connection->sourceIDLength;
        memcpy(out + headerLength, connection->sourceID, connection->sourceIDLength);
        headerLength += connection->sourceIDLength;
        if (level == OGQUICSpaceInitial) {
            headerLength += OGVarintWrite(out + headerLength, connection->tokenLength);
            if (connection->tokenLength) memcpy(out + headerLength, connection->token, connection->tokenLength);
            headerLength += connection->tokenLength;
        }
        lengthOffset = headerLength;
        headerLength += 2;
    }
    for (int i = 0; i < OGQUICPacketNumberLength; i++) out[headerLength + i] = (uint8_t)(number >> (8 * (OGQUICPacketNumberLength - 1 - i)));
    headerLength += OGQUICPacketNumberLength;
    if (headerLength + OGQUICTagLength + 8 > capacity) {
        free(record);
        return 0;
    }
    payloadCapacity = capacity - headerLength - OGQUICTagLength;
    if (payloadCapacity > sizeof(payload)) payloadCapacity = sizeof(payload);
    if (connection->closePending) {
        size_t reasonLength = strlen(connection->closeReason);
        payload[payloadLength++] = 0x1c;
        payloadLength += OGVarintWrite(payload + payloadLength, connection->closeError);
        payloadLength += OGVarintWrite(payload + payloadLength, 0);
        payloadLength += OGVarintWrite(payload + payloadLength, reasonLength);
        memcpy(payload + payloadLength, connection->closeReason, reasonLength);
        payloadLength += reasonLength;
    } else {
        if (space->ackPending) {
            size_t ack = OGWriteAckFrame(connection, space, payload, payloadCapacity, now);
            payloadLength += ack;
            if (ack) {
                space->ackPending = 0;
                space->ackImmediate = 0;
                if (level == OGQUICSpaceApplication) connection->ackElicitingReceived = 0;
            }
        }
        if (OGConnectionCanSendData(connection, space)) {
            size_t before = payloadLength;
            payloadLength += OGWriteCryptoFrames(connection, space, record, payload + payloadLength, payloadCapacity - payloadLength);
            if (level == OGQUICSpaceApplication && connection->state == OGQUICStateEstablished)
                payloadLength += OGWriteApplicationFrames(connection, record, payload + payloadLength, payloadCapacity - payloadLength);
            if (payloadLength > before) ackEliciting = 1;
            if ((space->probe || (level == OGQUICSpaceApplication && connection->pingPending)) && !ackEliciting && payloadLength < payloadCapacity) {
                payload[payloadLength++] = 0x01;
                ackEliciting = 1;
            }
            if (level == OGQUICSpaceApplication && ackEliciting) connection->pingPending = 0;
            space->probe = 0;
        }
    }
    if (!payloadLength) {
        free(record);
        return 0;
    }
    if (headerLength + payloadLength + OGQUICTagLength < minimumLength) {
        size_t padding = minimumLength - headerLength - payloadLength - OGQUICTagLength;
        if (padding > payloadCapacity - payloadLength) padding = payloadCapacity - payloadLength;
        memset(payload + payloadLength, 0, padding);
        payloadLength += padding;
    }
    if (payloadLength + OGQUICPacketNumberLength < 4) {
        payload[payloadLength++] = 0;
    }
    if (lengthOffset) {
        size_t length = OGQUICPacketNumberLength + payloadLength + OGQUICTagLength;
        out[lengthOffset] = (uint8_t)(0x40 | (length >> 8));
        out[lengthOffset + 1] = (uint8_t)length;
    }
    memcpy(out + headerLength, payload, payloadLength);
    if (!OGKeysSeal(&space->send, number, out, headerLength, out + headerLength, payloadLength)) {
        free(record);
        OGConnectionFail(connection, "packet encryption failed");
        return 0;
    }
    packetLength = headerLength + payloadLength + OGQUICTagLength;
    OGKeysMask(&space->send, out + headerLength - OGQUICPacketNumberLength + 4, mask);
    out[0] ^= mask[0] & (level == OGQUICSpaceApplication ? 0x1f : 0x0f);
    for (int i = 0; i < OGQUICPacketNumberLength; i++) out[headerLength - OGQUICPacketNumberLength + i] ^= mask[1 + i];
    space->nextNumber++;
    record->number = number;
    record->time = now;
    record->size = packetLength;
    record->ackEliciting = ackEliciting;
    if (ackEliciting || record->frameCount) {
        OGQUICSentPacket **link = &space->sent;
        while (*link) link = &(*link)->next;
        *link = record;
        if (ackEliciting) {
            connection->bytesInFlight += packetLength;
            space->lastAckElicitingTime = now;
            connection->lastSent = now;
        }
    } else {
        free(record);
    }
    return packetLength;
}

size_t OGQUICConnectionSend(OGQUICConnection *connection, uint8_t *out, size_t capacity, uint64_t now)
{
    size_t length = 0;
    if (capacity > OGQUICDatagramLimit) capacity = OGQUICDatagramLimit;
    if (connection->state == OGQUICStateClosed && !connection->closePending) return 0;
    if (OGSpaceWantsSend(connection, OGQUICSpaceInitial)) {
        length = OGBuildPacket(connection, OGQUICSpaceInitial, out, capacity, OGQUICDatagramLimit, now);
        if (connection->closePending) connection->closePending = 0;
        return length;
    }
    for (int level = OGQUICSpaceHandshake; level < OGQUICSpaceCount; level++) {
        if (!OGSpaceWantsSend(connection, level)) continue;
        length += OGBuildPacket(connection, level, out + length, capacity - length, 0, now);
        if (level == OGQUICSpaceApplication) break;
    }
    if (connection->closePending && length) connection->closePending = 0;
    return length;
}

int OGQUICConnectionState(const OGQUICConnection *connection)
{
    return connection->state;
}

const char *OGQUICConnectionError(const OGQUICConnection *connection)
{
    return connection->error;
}

int OGQUICConnectionPeerCloseError(const OGQUICConnection *connection, uint64_t *error)
{
    if (!connection->peerClosed) return 0;
    *error = connection->peerCloseError;
    return 1;
}

int OGQUICConnectionPeerCertificateHash(const OGQUICConnection *connection, uint8_t out[32])
{
    return connection && OGQUICTLSPeerCertificateHash(connection->tls, out);
}

int OGQUICConnectionCertificateChanged(const OGQUICConnection *connection)
{
    return connection && OGQUICTLSCertificateChanged(connection->tls);
}

void OGQUICConnectionClose(OGQUICConnection *connection, uint64_t error, const char *reason)
{
    size_t length = reason ? strlen(reason) : 0;
    if (connection->state == OGQUICStateClosed) return;
    if (length >= sizeof(connection->closeReason)) length = sizeof(connection->closeReason) - 1;
    if (length) memcpy(connection->closeReason, reason, length);
    connection->closeReason[length] = 0;
    connection->closeError = error;
    connection->closePending = 1;
    connection->state = OGQUICStateClosed;
    if (!connection->error) connection->error = "connection closed";
}

int64_t OGQUICStreamOpen(OGQUICConnection *connection, int bidirectional)
{
    uint64_t *opened = bidirectional ? &connection->openedBidi : &connection->openedUni;
    uint64_t limit = bidirectional ? connection->peerMaxStreamsBidi : connection->peerMaxStreamsUni;
    int64_t id;
    if (connection->state != OGQUICStateEstablished || *opened >= limit) return -1;
    id = (int64_t)((*opened << 2) | (bidirectional ? 0 : 2));
    if (!OGStreamCreate(connection, id)) return -1;
    (*opened)++;
    return id;
}

int64_t OGQUICStreamAccept(OGQUICConnection *connection)
{
    for (OGQUICStream *stream = connection->streams; stream; stream = stream->next) {
        if (stream->accepted) continue;
        stream->accepted = 1;
        return stream->id;
    }
    return -1;
}

size_t OGQUICStreamWritable(OGQUICConnection *connection, int64_t id)
{
    OGQUICStream *stream = OGStreamFind(connection, id);
    if (!stream || stream->resetPending || stream->send.fin || connection->state != OGQUICStateEstablished) return 0;
    return stream->send.data.length >= OGQUICStreamSendLimit ? 0 : (size_t)(OGQUICStreamSendLimit - stream->send.data.length);
}

size_t OGQUICStreamWrite(OGQUICConnection *connection, int64_t id, const uint8_t *bytes, size_t length, int fin)
{
    OGQUICStream *stream = OGStreamFind(connection, id);
    size_t accepted = OGQUICStreamWritable(connection, id);
    size_t requested = length;
    if (!stream || (!accepted && length) || stream->send.fin || stream->resetPending) return 0;
    if (length > accepted) length = accepted;
    if (length && !OGQUICBufferAppend(&stream->send.data, bytes, length)) return 0;
    if (fin && length == requested) stream->send.fin = 1;
    return length;
}

size_t OGQUICStreamRead(OGQUICConnection *connection, int64_t id, uint8_t *bytes, size_t capacity, int *finished)
{
    OGQUICStream *stream = OGStreamFind(connection, id);
    size_t length;
    *finished = 0;
    if (!stream) {
        *finished = 1;
        return 0;
    }
    if (stream->resetReceived) {
        *finished = 1;
        stream->resetReceived = 2;
        OGStreamCollect(connection, stream);
        return 0;
    }
    length = OGReceiveBufferRead(&stream->receive, bytes, capacity);
    if (length) {
        connection->consumedData += length;
        if (connection->localMaxData - connection->consumedData < OGQUICConnectionWindow / 2) {
            connection->localMaxData = connection->consumedData + OGQUICConnectionWindow;
            connection->maxDataPending = 1;
        }
        if (!stream->receive.hasFinal && stream->receiveLimit - stream->receive.readOffset < OGQUICStreamWindow / 2) {
            stream->receiveLimit = stream->receive.readOffset + OGQUICStreamWindow;
            stream->maxStreamDataPending = 1;
        }
    }
    if (stream->receive.hasFinal && stream->receive.readOffset == stream->receive.finalOffset) {
        *finished = 1;
        OGStreamCollect(connection, stream);
    }
    return length;
}

void OGQUICStreamReset(OGQUICConnection *connection, int64_t id, uint64_t error)
{
    OGQUICStream *stream = OGStreamFind(connection, id);
    int local, unidirectional;
    if (!stream) return;
    local = (stream->id & 1) == 0;
    unidirectional = (stream->id & 2) != 0;
    if ((local || !unidirectional) && !stream->resetPending && !(stream->send.fin && stream->send.finAcked)) {
        stream->resetPending = 1;
        stream->resetError = error;
        OGRangeFree(&stream->send.lost);
    }
    if ((!local || !unidirectional) && !stream->resetReceived && !(stream->receive.hasFinal && stream->receive.readOffset == stream->receive.finalOffset)) {
        stream->stopPending = 1;
        stream->resetReceived = 2;
        OGReceiveBufferFree(&stream->receive);
    }
    OGStreamCollect(connection, stream);
}

int OGQUICStreamExists(OGQUICConnection *connection, int64_t id)
{
    return OGStreamFind(connection, id) != NULL;
}

size_t OGQUICDatagramMaximum(const OGQUICConnection *connection)
{
    size_t maximum = OGQUICDatagramLimit - 1 - connection->destinationIDLength - OGQUICPacketNumberLength - OGQUICTagLength - 1 - 2;
    if (!connection->options.enableDatagrams || !connection->peerMaxDatagram) return 0;
    if (connection->peerMaxDatagram < maximum) maximum = connection->peerMaxDatagram;
    return maximum;
}

int OGQUICDatagramSend(OGQUICConnection *connection, const uint8_t *bytes, size_t length)
{
    size_t count = 0;
    if (connection->state != OGQUICStateEstablished || !length || length > OGQUICDatagramMaximum(connection)) return 0;
    for (OGQUICDatagram *datagram = connection->datagramsOut; datagram; datagram = datagram->next) count++;
    if (count >= OGQUICDatagramQueueLimit) return 0;
    return OGEnqueueDatagram(&connection->datagramsOut, NULL, bytes, length);
}

size_t OGQUICDatagramReceive(OGQUICConnection *connection, uint8_t *bytes, size_t capacity)
{
    OGQUICDatagram *datagram = connection->datagramsIn;
    size_t length;
    if (!datagram) return 0;
    connection->datagramsIn = datagram->next;
    connection->datagramsInCount--;
    length = datagram->length < capacity ? datagram->length : capacity;
    memcpy(bytes, datagram->bytes, length);
    free(datagram);
    return length;
}
