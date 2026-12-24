#ifndef TGWalletCrypto_h
#define TGWalletCrypto_h

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define TGWalletCryptoKeyLength 32
#define TGWalletCryptoMnemonicHalfWordCount 12
#define TGWalletCryptoMnemonicMaxWordCount 24
#define TGWalletCryptoBackupTextLength 215
#define TGWalletCryptoBackupShareCount 3
#define TGWalletCryptoSignatureLength 64

typedef struct {
    uint8_t publicKey[TGWalletCryptoKeyLength];
    uint8_t privateKey[TGWalletCryptoKeyLength];
} TGWalletCryptoKeyPair;

int TGWalletCryptoMnemonicWordIndex(const char *word);
const char *TGWalletCryptoMnemonicWord(int index);
bool TGWalletCryptoMnemonicIsValid(const char *const *words, size_t count);
bool TGWalletCryptoMnemonicHalfPublicKey(const char *const *words, uint8_t publicKey[TGWalletCryptoKeyLength]);
bool TGWalletCryptoMnemonicSigningPublicKey(const char *const *words, size_t count, uint8_t publicKey[TGWalletCryptoKeyLength]);
bool TGWalletCryptoMnemonicAnchorPublicKey(const char *const *words, size_t count, uint8_t publicKey[TGWalletCryptoKeyLength]);

bool TGWalletCryptoWalletAddress(const uint8_t anchorPublicKey[TGWalletCryptoKeyLength], int32_t *workchain, uint8_t hash[TGWalletCryptoKeyLength]);
bool TGWalletCryptoMnemonicSignTonProof(const char *const *words, size_t count, int32_t workchain, const uint8_t addressHash[TGWalletCryptoKeyLength], const char *domain, size_t domainLength, uint64_t timestamp, const uint8_t *payload, size_t payloadLength, uint8_t signature[TGWalletCryptoSignatureLength]);

bool TGWalletCryptoGenerateKeyPair(TGWalletCryptoKeyPair *keyPair);
bool TGWalletCryptoSharedSecret(const uint8_t privateKey[TGWalletCryptoKeyLength], const uint8_t peerPublicKey[TGWalletCryptoKeyLength], uint8_t secret[TGWalletCryptoKeyLength]);
uint8_t *TGWalletCryptoEncryptMessage(const uint8_t *message, size_t length, const uint8_t secret[TGWalletCryptoKeyLength], size_t *outputLength);
uint8_t *TGWalletCryptoDecryptMessage(const uint8_t *data, size_t length, const uint8_t secret[TGWalletCryptoKeyLength], size_t *outputLength);

bool TGWalletCryptoCombineBackupShares(const TGWalletCryptoKeyPair *keyPair, const uint8_t *const envelopes[TGWalletCryptoBackupShareCount], const size_t lengths[TGWalletCryptoBackupShareCount], uint8_t text[TGWalletCryptoBackupTextLength]);
bool TGWalletCryptoSplitBackupText(const uint8_t text[TGWalletCryptoBackupTextLength], const uint8_t holderPublicKeys[TGWalletCryptoBackupShareCount][TGWalletCryptoKeyLength], uint8_t *envelopes[TGWalletCryptoBackupShareCount], size_t lengths[TGWalletCryptoBackupShareCount]);

void TGWalletCryptoFree(void *data, size_t length);
void TGWalletCryptoClear(void *data, size_t length);

#ifdef __cplusplus
}
#endif

#endif
