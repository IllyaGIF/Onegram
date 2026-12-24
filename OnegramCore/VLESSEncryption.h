#ifndef VLESS_ENCRYPTION_H
#define VLESS_ENCRYPTION_H

#include "OGCoreStream.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    VLEncryptionModeNative = 0,
    VLEncryptionModeXorPublic = 1,
    VLEncryptionModeRandom = 2
} VLEncryptionMode;

typedef enum {
    VLEncryptionOK = 0,
    VLEncryptionFailureIO,
    VLEncryptionFailureKey,
    VLEncryptionFailureReply
} VLEncryptionFailure;

typedef struct VLEncryptionClient VLEncryptionClient;
typedef struct VLEncryption VLEncryption;

int VLEncryptionIsPlain(const char *text);
int VLEncryptionValidate(const char *text);
int VLEncryptionHardwareAES(void);
VLEncryptionClient *VLEncryptionClientShared(const char *scope, const char *text, int useAES);
void VLEncryptionClientRelease(VLEncryptionClient *client);
VLEncryptionMode VLEncryptionClientMode(const VLEncryptionClient *client);

VLEncryption *VLEncryptionOpen(VLEncryptionClient *client, const OGCoreStream *lower, VLEncryptionFailure *failure);
int VLEncryptionWrite(VLEncryption *encryption, const uint8_t *bytes, size_t length);
ssize_t VLEncryptionRead(VLEncryption *encryption, uint8_t *bytes, size_t capacity);
int VLEncryptionPending(const VLEncryption *encryption);
int VLEncryptionResumed(const VLEncryption *encryption);
int VLEncryptionStale(const VLEncryption *encryption);
void VLEncryptionPassThrough(VLEncryption *encryption);
void VLEncryptionClose(VLEncryption *encryption);

#ifdef __cplusplus
}
#endif

#endif
