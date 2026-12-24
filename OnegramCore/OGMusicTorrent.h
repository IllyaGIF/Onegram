#ifndef OG_MUSIC_TORRENT_H
#define OG_MUSIC_TORRENT_H

#include <stdint.h>
#include <stddef.h>
#include <stdbool.h>

typedef struct {
    const uint8_t *bytes;
    size_t length;
} OGTorrentBytes;

typedef struct {
    OGTorrentBytes name;
    int64_t offset;
    int64_t length;
} OGTorrentFile;

typedef struct {
    uint8_t hash[20];
    OGTorrentBytes pieces;
    uint32_t pieceSize;
    int64_t size;
    unsigned count;
    OGTorrentFile *files;
} OGMusicTorrent;

typedef struct {
    char host[46];
    uint16_t port;
} OGTorrentAddress;

typedef struct {
    uint8_t state[256];
    uint8_t i;
    uint8_t j;
} OGTorrentCipher;

typedef struct {
    int fd;
    bool unchoked;
    bool encrypted;
    OGTorrentCipher sending;
    OGTorrentCipher receiving;
    uint8_t *bits;
    size_t bitCount;
    int (*cancelled)(void *);
    void *context;
} OGTorrentPeer;

typedef enum {
    OGTorrentPieceComplete,
    OGTorrentPieceMissing,
    OGTorrentPieceCorrupt,
    OGTorrentPieceBroken
} OGTorrentPieceResult;

bool OGTorrentParseInfo(const uint8_t *data, size_t length, OGMusicTorrent *torrent);
size_t OGTorrentPeers(const uint8_t *data, size_t length, OGTorrentAddress *addresses, size_t capacity);
bool OGTorrentHandshake(OGTorrentPeer *peer, const OGMusicTorrent *torrent, const uint8_t identifier[20], bool obfuscated);
bool OGTorrentPeerHasPiece(const OGTorrentPeer *peer, uint32_t index);
OGTorrentPieceResult OGTorrentReadPiece(OGTorrentPeer *peer, const OGMusicTorrent *torrent, uint32_t index, uint8_t *out, size_t length);
void OGTorrentDisconnect(OGTorrentPeer *peer);

#endif
