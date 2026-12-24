#include "OGMusicTorrent.h"
#include "OGCoreSupport.h"
#include <arpa/inet.h>
#include <errno.h>
#include <openssl/bn.h>
#include <openssl/sha.h>
#include <poll.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

typedef struct OGEntry {
    uint8_t type;
    int64_t number;
    OGTorrentBytes value;
    struct OGEntry *end;
} OGEntry;

typedef struct {
    const uint8_t *cursor;
    const uint8_t *end;
    OGEntry *next;
    OGEntry *limit;
} OGDecoder;

static bool digits(OGDecoder *d, uint8_t delimiter, int64_t *value)
{
    const uint8_t *start = d->cursor;
    int64_t n = 0;
    while (d->cursor < d->end && *d->cursor != delimiter) {
        unsigned digit = *d->cursor++ - '0';
        if (digit > 9 || n > (INT64_MAX - digit) / 10) return false;
        n = n * 10 + digit;
    }
    if (d->cursor == d->end || d->cursor == start || (*start == '0' && d->cursor - start > 1)) return false;
    d->cursor++;
    *value = n;
    return true;
}

static bool decode(OGDecoder *d, unsigned depth)
{
    if (depth > 24 || d->next == d->limit || d->cursor == d->end) return false;
    OGEntry *entry = d->next++;
    entry->value.bytes = d->cursor;
    entry->type = *d->cursor;
    if (entry->type == 'i') {
        d->cursor++;
        bool negative = d->cursor != d->end && *d->cursor == '-';
        if (negative) d->cursor++;
        if (!digits(d, 'e', &entry->number) || (negative && !entry->number)) return false;
        if (negative) entry->number = -entry->number;
    } else if (entry->type == 'l' || entry->type == 'd') {
        d->cursor++;
        while (d->cursor < d->end && *d->cursor != 'e') {
            if (entry->type == 'd') {
                OGEntry *key = d->next;
                if (!decode(d, depth + 1) || key->type != 's') return false;
            }
            if (!decode(d, depth + 1)) return false;
        }
        if (d->cursor == d->end) return false;
        d->cursor++;
    } else {
        int64_t length;
        if (!digits(d, ':', &length) || length > d->end - d->cursor) return false;
        entry->type = 's';
        entry->value.bytes = d->cursor;
        d->cursor += length;
    }
    entry->end = d->next;
    entry->value.length = d->cursor - entry->value.bytes;
    return true;
}

static OGEntry *dictionary(const uint8_t *data, size_t length)
{
    if (!data || !length || length > 8 * 1024 * 1024 || *data != 'd') return NULL;
    size_t count = length / 2 + 1;
    if (count > 65536) count = 65536;
    OGEntry *entries = calloc(count, sizeof(*entries));
    if (!entries) return NULL;
    OGDecoder d = {data, data + length, entries, entries + count};
    if (decode(&d, 0) && d.cursor == d.end) return entries;
    free(entries);
    return NULL;
}

static OGEntry *field(OGEntry *dict, const char *name, char type)
{
    if (!dict || dict->type != 'd') return NULL;
    OGEntry *result = NULL;
    size_t size = strlen(name);
    for (OGEntry *key = dict + 1; key < dict->end; key = key[1].end) {
        if (key->value.length == size && !memcmp(key->value.bytes, name, size)) {
            if (result || key[1].type != type) return NULL;
            result = key + 1;
        }
    }
    return result;
}

static bool parseInfo(OGEntry *info, OGMusicTorrent *t)
{
    OGEntry *pieceSize = field(info, "piece length", 'i');
    OGEntry *pieces = field(info, "pieces", 's');
    if (!pieceSize || !pieces || pieceSize->number <= 0 || pieceSize->number > 16 * 1024 * 1024 || pieces->value.length % 20) return false;
    t->pieceSize = (uint32_t)pieceSize->number;
    t->pieces = pieces->value;
    SHA1(info->value.bytes, info->value.length, t->hash);
    OGEntry *files = field(info, "files", 'l');
    if (files && field(info, "length", 'i')) return false;
    OGEntry *first = files ? files + 1 : info;
    OGEntry *end = files ? files->end : info->end;
    unsigned count = 0;
    for (OGEntry *file = first; file < end; file = file->end) count++;
    if (!count || count > 4096 || !(t->files = calloc(count, sizeof(*t->files)))) return false;
    for (OGEntry *file = first; file < end; file = file->end) {
        OGEntry *length = field(file, "length", 'i');
        if (!length || length->number < 0 || length->number > INT64_MAX - t->size) return false;
        OGEntry *name = NULL;
        if (files) {
            OGEntry *path = field(file, "path.utf-8", 'l');
            if (!path) path = field(file, "path", 'l');
            if (!path) return false;
            for (OGEntry *part = path + 1; part < path->end; part = part->end) {
                if (part->type != 's') return false;
                name = part;
            }
        } else {
            name = field(file, "name.utf-8", 's');
            if (!name) name = field(file, "name", 's');
        }
        if (!name || !name->value.length || name->value.length > 1024 || memchr(name->value.bytes, 0, name->value.length)) return false;
        t->files[t->count++] = (OGTorrentFile){name->value, t->size, length->number};
        t->size += length->number;
    }
    return t->size > 0 && (t->size - 1) / t->pieceSize + 1 == (int64_t)(t->pieces.length / 20);
}

bool OGTorrentParseInfo(const uint8_t *data, size_t length, OGMusicTorrent *torrent)
{
    OGEntry *info = dictionary(data, length);
    OGMusicTorrent result = {0};
    bool valid = info && parseInfo(info, &result);
    free(info);
    if (!valid) {
        free(result.files);
        return false;
    }
    *torrent = result;
    return true;
}

static bool address(OGTorrentAddress *out, const uint8_t *bytes, int family, unsigned port)
{
    if (port < 1024 || port > 65535) return false;
    if (family == AF_INET) {
        unsigned a = bytes[0], b = bytes[1];
        if (!a || a == 10 || a == 127 || a >= 224 || (a == 169 && b == 254) ||
            (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168) ||
            (a == 100 && b >= 64 && b <= 127) || (a == 198 && (b == 18 || b == 19))) return false;
    } else if ((bytes[0] & 0xe0) != 0x20) return false;
    out->port = (uint16_t)port;
    return inet_ntop(family, bytes, out->host, sizeof(out->host)) != NULL;
}

size_t OGTorrentPeers(const uint8_t *data, size_t length, OGTorrentAddress *out, size_t capacity)
{
    OGEntry *root = dictionary(data, length);
    size_t count = 0;
    if (!root) return 0;
    for (unsigned size = 4; size <= 16; size *= 4) {
        OGEntry *peers = field(root, size == 4 ? "peers" : "peers6", 's');
        if (!peers || peers->value.length % (size + 2)) continue;
        for (size_t i = 0; i < peers->value.length && count < capacity; i += size + 2) {
            const uint8_t *p = peers->value.bytes + i;
            if (address(out + count, p, size == 4 ? AF_INET : AF_INET6, p[size] * 256 + p[size+1])) count++;
        }
    }
    OGEntry *list = field(root, "peers", 'l');
    if (list) {
        for (OGEntry *item = list + 1; item < list->end && count < capacity; item = item->end) {
            OGEntry *ip = field(item, "ip", 's'), *port = field(item, "port", 'i');
            char host[46] = {0};
            uint8_t bytes[16];
            if (!ip || !port || port->number < 1024 || port->number > 65535 || ip->value.length >= sizeof(host)) continue;
            memcpy(host, ip->value.bytes, ip->value.length);
            int family = strchr(host, ':') ? AF_INET6 : AF_INET;
            if (inet_pton(family, host, bytes) == 1 && address(out + count, bytes, family, (unsigned)port->number)) count++;
        }
    }
    free(root);
    return count;
}

static double now(void)
{
    struct timeval t;
    gettimeofday(&t, NULL);
    return t.tv_sec + t.tv_usec / 1000000.0;
}

static const uint8_t OGTorrentPrime[96] = {
    0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xC9, 0x0F, 0xDA, 0xA2, 0x21, 0x68, 0xC2, 0x34,
    0xC4, 0xC6, 0x62, 0x8B, 0x80, 0xDC, 0x1C, 0xD1, 0x29, 0x02, 0x4E, 0x08, 0x8A, 0x67, 0xCC, 0x74,
    0x02, 0x0B, 0xBE, 0xA6, 0x3B, 0x13, 0x9B, 0x22, 0x51, 0x4A, 0x08, 0x79, 0x8E, 0x34, 0x04, 0xDD,
    0xEF, 0x95, 0x19, 0xB3, 0xCD, 0x3A, 0x43, 0x1B, 0x30, 0x2B, 0x0A, 0x6D, 0xF2, 0x5F, 0x14, 0x37,
    0x4F, 0xE1, 0x35, 0x6D, 0x6D, 0x51, 0xC2, 0x45, 0xE4, 0x85, 0xB5, 0x76, 0x62, 0x5E, 0x7E, 0xC6,
    0xF4, 0x4C, 0x42, 0xE9, 0xA6, 0x3A, 0x36, 0x21, 0x00, 0x00, 0x00, 0x00, 0x00, 0x09, 0x05, 0x63
};
static const size_t OGTorrentKeySize = 96;
static const size_t OGTorrentPadLimit = 512;
static const uint32_t OGTorrentCryptoRC4 = 2;

static void cipherApply(OGTorrentCipher *cipher, uint8_t *bytes, size_t length)
{
    for (size_t k = 0; k < length; k++) {
        cipher->i++;
        cipher->j += cipher->state[cipher->i];
        uint8_t swap = cipher->state[cipher->i];
        cipher->state[cipher->i] = cipher->state[cipher->j];
        cipher->state[cipher->j] = swap;
        bytes[k] ^= cipher->state[(uint8_t)(cipher->state[cipher->i] + cipher->state[cipher->j])];
    }
}

static void cipherStart(OGTorrentCipher *cipher, const char *label, const uint8_t secret[96], const uint8_t hash[20])
{
    uint8_t material[4 + 96 + 20];
    uint8_t key[20];
    memcpy(material, label, 4);
    memcpy(material + 4, secret, 96);
    memcpy(material + 100, hash, 20);
    SHA1(material, sizeof(material), key);
    for (unsigned k = 0; k < 256; k++) cipher->state[k] = (uint8_t)k;
    uint8_t j = 0;
    for (unsigned k = 0; k < 256; k++) {
        j += cipher->state[k] + key[k % sizeof(key)];
        uint8_t swap = cipher->state[k];
        cipher->state[k] = cipher->state[j];
        cipher->state[j] = swap;
    }
    cipher->i = 0;
    cipher->j = 0;
    uint8_t discard[1024] = {0};
    cipherApply(cipher, discard, sizeof(discard));
}

static void labelledHash(const char *label, const uint8_t *data, size_t length, uint8_t digest[20])
{
    uint8_t material[4 + 96];
    memcpy(material, label, 4);
    memcpy(material + 4, data, length);
    SHA1(material, 4 + length, digest);
}

static bool transfer(OGTorrentPeer *peer, void *data, size_t size, bool writing, double deadline)
{
    uint8_t *cursor = data;
    uint8_t *sealed = NULL;
    if (writing && peer->encrypted && size) {
        sealed = malloc(size);
        if (!sealed) return false;
        memcpy(sealed, data, size);
        cipherApply(&peer->sending, sealed, size);
        cursor = sealed;
    }
    while (size && now() < deadline) {
        if (peer->cancelled && peer->cancelled(peer->context)) break;
        struct pollfd event = {peer->fd, writing ? POLLOUT : POLLIN, 0};
        int ready = poll(&event, 1, 200);
        if (ready == 0 || (ready < 0 && errno == EINTR)) continue;
        if (ready < 0 || !(event.revents & event.events)) break;
        ssize_t n = writing ? send(peer->fd, cursor, size, 0) : recv(peer->fd, cursor, size, 0);
        if (n < 0 && (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK)) continue;
        if (n <= 0) break;
        if (!writing && peer->encrypted) cipherApply(&peer->receiving, cursor, (size_t)n);
        size -= n;
        cursor += n;
    }
    free(sealed);
    return !size;
}

static bool exchangeKeys(const uint8_t *remote, const uint8_t *exponent, size_t exponentLength, uint8_t local[96], uint8_t secret[96])
{
    BN_CTX *context = BN_CTX_new();
    BIGNUM *prime = BN_bin2bn(OGTorrentPrime, sizeof(OGTorrentPrime), NULL);
    BIGNUM *generator = BN_new();
    BIGNUM *power = BN_bin2bn(exponent, (int)exponentLength, NULL);
    BIGNUM *result = BN_new();
    BIGNUM *peerKey = remote ? BN_bin2bn(remote, (int)OGTorrentKeySize, NULL) : NULL;
    bool done = context && prime && generator && power && result && (!remote || peerKey) && BN_set_word(generator, 2);
    if (done && !remote)
        done = BN_mod_exp(result, generator, power, prime, context) && BN_bn2binpad(result, local, (int)OGTorrentKeySize) == (int)OGTorrentKeySize;
    if (done && remote) {
        BIGNUM *limit = BN_new();
        done = limit && BN_sub(limit, prime, BN_value_one()) && BN_cmp(peerKey, BN_value_one()) > 0 && BN_cmp(peerKey, limit) < 0 &&
            BN_mod_exp(result, peerKey, power, prime, context) && BN_bn2binpad(result, secret, (int)OGTorrentKeySize) == (int)OGTorrentKeySize;
        BN_free(limit);
    }
    BN_free(peerKey);
    BN_clear_free(result);
    BN_clear_free(power);
    BN_free(generator);
    BN_free(prime);
    BN_CTX_free(context);
    return done;
}

static bool negotiate(OGTorrentPeer *peer, const OGMusicTorrent *torrent, double deadline)
{
    uint8_t exponent[20];
    uint8_t opening[96 + 512];
    uint8_t remote[96];
    uint8_t secret[96];
    arc4random_buf(exponent, sizeof(exponent));
    if (!exchangeKeys(NULL, exponent, sizeof(exponent), opening, NULL)) return false;
    size_t openingPad = OGCoreRandomUniform((uint32_t)OGTorrentPadLimit + 1);
    arc4random_buf(opening + OGTorrentKeySize, openingPad);
    if (!transfer(peer, opening, OGTorrentKeySize + openingPad, true, deadline) || !transfer(peer, remote, sizeof(remote), false, deadline)) return false;
    bool agreed = exchangeKeys(remote, exponent, sizeof(exponent), NULL, secret);
    memset(exponent, 0, sizeof(exponent));
    if (!agreed) return false;

    uint8_t request[20 + 20 + 16];
    uint8_t skey[20];
    labelledHash("req1", secret, sizeof(secret), request);
    labelledHash("req2", torrent->hash, 20, request + 20);
    labelledHash("req3", secret, sizeof(secret), skey);
    for (unsigned k = 0; k < 20; k++) request[20 + k] ^= skey[k];
    memset(request + 40, 0, 16);
    request[51] = (uint8_t)OGTorrentCryptoRC4;
    cipherStart(&peer->sending, "keyA", secret, torrent->hash);
    cipherStart(&peer->receiving, "keyB", secret, torrent->hash);
    memset(secret, 0, sizeof(secret));
    cipherApply(&peer->sending, request + 40, 16);
    if (!transfer(peer, request, sizeof(request), true, deadline)) return false;

    uint8_t marker[8] = {0};
    cipherApply(&peer->receiving, marker, sizeof(marker));
    uint8_t received[512 + 8];
    size_t length = 0;
    while (length < sizeof(marker) || memcmp(received + length - sizeof(marker), marker, sizeof(marker))) {
        if (length == sizeof(received) || !transfer(peer, received + length, 1, false, deadline)) return false;
        length++;
    }
    peer->encrypted = true;
    uint8_t selection[6];
    if (!transfer(peer, selection, sizeof(selection), false, deadline)) return false;
    uint32_t selected = (uint32_t)selection[0] << 24 | (uint32_t)selection[1] << 16 | (uint32_t)selection[2] << 8 | selection[3];
    size_t skipped = (size_t)selection[4] << 8 | selection[5];
    if (selected != OGTorrentCryptoRC4 || skipped > OGTorrentPadLimit) return false;
    uint8_t answerPad[512];
    return transfer(peer, answerPad, skipped, false, deadline);
}

void OGTorrentDisconnect(OGTorrentPeer *peer)
{
    if (peer->fd >= 0) close(peer->fd);
    free(peer->bits);
    peer->bits = NULL;
    peer->fd = -1;
    peer->unchoked = false;
    peer->encrypted = false;
}

bool OGTorrentHandshake(OGTorrentPeer *peer, const OGMusicTorrent *torrent, const uint8_t identifier[20], bool obfuscated)
{
    double deadline = now() + 6;
    peer->encrypted = false;
    if (obfuscated && !negotiate(peer, torrent, deadline)) return false;
    uint8_t message[68] = "\023BitTorrent protocol";
    memcpy(message + 28, torrent->hash, 20);
    memcpy(message + 48, identifier, 20);
    if (!transfer(peer, message, sizeof(message), true, deadline) ||
        !transfer(peer, message, sizeof(message), false, deadline) ||
        memcmp(message, "\023BitTorrent protocol", 20) || memcmp(message + 28, torrent->hash, 20) ||
        !memcmp(message + 48, identifier, 20)) return false;
    peer->bitCount = torrent->pieces.length / 20;
    uint8_t interested[5] = {0, 0, 0, 1, 2};
    return transfer(peer, interested, sizeof(interested), true, deadline);
}

static uint32_t blockLength(uint32_t start, uint32_t size)
{
    return size - start < 16384 ? size - start : 16384;
}

bool OGTorrentPeerHasPiece(const OGTorrentPeer *peer, uint32_t index)
{
    return !peer->bits || (index < peer->bitCount && (peer->bits[index / 8] & (128 >> (index % 8))));
}

OGTorrentPieceResult OGTorrentReadPiece(OGTorrentPeer *peer, const OGMusicTorrent *torrent, uint32_t index, uint8_t *out, size_t length)
{
    if (index >= torrent->pieces.length / 20 || index >= peer->bitCount || !out) return OGTorrentPieceBroken;
    int64_t remaining = torrent->size - (int64_t)index * torrent->pieceSize;
    if (!length || length > 16 * 1024 * 1024 || length != (size_t)(remaining < torrent->pieceSize ? remaining : torrent->pieceSize)) return OGTorrentPieceBroken;
    double deadline = now() + 10;
    uint32_t blocks = (uint32_t)((length + 16383) / 16384);
    uint8_t state[1024] = {0};
    uint32_t pending = 0, next = 0;
    size_t done = 0;
    while (done < length) {
        if (!OGTorrentPeerHasPiece(peer, index)) return OGTorrentPieceMissing;
        while (peer->unchoked && pending < 12 && next < blocks) {
            if (state[next]) {
                next++;
                continue;
            }
            uint32_t start = next * 16384;
            uint8_t request[17] = {0, 0, 0, 13, 6};
            uint32_t fields[] = {htonl(index), htonl(start), htonl(blockLength(start, (uint32_t)length))};
            memcpy(request + 5, fields, sizeof(fields));
            if (!transfer(peer, request, sizeof(request), true, deadline)) return OGTorrentPieceBroken;
            state[next++] = 1;
            pending++;
        }
        uint32_t size;
        if (!transfer(peer, &size, 4, false, deadline)) return OGTorrentPieceBroken;
        size = ntohl(size);
        if (!size) continue;
        uint8_t type;
        if (!transfer(peer, &type, 1, false, deadline)) return OGTorrentPieceBroken;
        if (type == 0 && size == 1) {
            peer->unchoked = false;
            for (uint32_t block = 0; block < blocks; block++)
                if (state[block] == 1) state[block] = 0;
            pending = 0;
            next = 0;
        } else if (type == 1 && size == 1) peer->unchoked = true;
        else if (type == 5 && !peer->bits && size == 1 + (peer->bitCount + 7) / 8) {
            peer->bits = malloc(size - 1);
            if (!peer->bits || !transfer(peer, peer->bits, size - 1, false, deadline)) return OGTorrentPieceBroken;
        } else if (type == 4 && size == 5) {
            uint32_t piece;
            if (!transfer(peer, &piece, 4, false, deadline)) return OGTorrentPieceBroken;
            piece = ntohl(piece);
            if (piece >= peer->bitCount) return OGTorrentPieceBroken;
            if (peer->bits) peer->bits[piece / 8] |= 128 >> (piece % 8);
        } else if (type == 7 && size > 9 && size <= 16393) {
            uint32_t fields[2];
            if (!transfer(peer, fields, 8, false, deadline)) return OGTorrentPieceBroken;
            uint32_t start = ntohl(fields[1]);
            uint32_t block = start / 16384;
            if (ntohl(fields[0]) != index || start % 16384 || block >= blocks || state[block] == 2 ||
                size - 9 != blockLength(start, (uint32_t)length)) return OGTorrentPieceBroken;
            if (!transfer(peer, out + start, size - 9, false, deadline)) return OGTorrentPieceBroken;
            if (state[block] == 1) pending--;
            state[block] = 2;
            done += size - 9;
            deadline = now() + 10;
        } else if (size != 1 || (type != 2 && type != 3)) return OGTorrentPieceBroken;
    }
    uint8_t digest[20];
    SHA1(out, length, digest);
    return memcmp(digest, torrent->pieces.bytes + index * 20, 20) ? OGTorrentPieceCorrupt : OGTorrentPieceComplete;
}
