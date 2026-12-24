#ifndef OG_CORE_TLS_HELLO_H
#define OG_CORE_TLS_HELLO_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    OGCoreTLSProfileChrome = 0,
    OGCoreTLSProfileFirefox,
    OGCoreTLSProfileSafari,
    OGCoreTLSProfileIOS,
    OGCoreTLSProfileAndroid,
    OGCoreTLSProfileEdge,
    OGCoreTLSProfile360,
    OGCoreTLSProfileQQ,
    OGCoreTLSProfileRandomized,
    OGCoreTLSProfileCount
} OGCoreTLSProfile;

enum {
    OGCoreTLSGroupX25519 = 0x001d,
    OGCoreTLSGroupP256 = 0x0017,
    OGCoreTLSGroupP384 = 0x0018,
    OGCoreTLSGroupP521 = 0x0019,
    OGCoreTLSGroupHybrid = 0x11ec,
    OGCoreTLSHelloListLimit = 40,
    OGCoreTLSHelloNameLimit = 8,
    OGCoreTLSHelloCookieLimit = 4096
};

typedef struct {
    OGCoreTLSProfile profile;
    uint16_t ciphers[OGCoreTLSHelloListLimit];
    size_t cipherCount;
    uint8_t extensions[OGCoreTLSHelloListLimit];
    size_t extensionCount;
    uint16_t groups[OGCoreTLSHelloListLimit];
    size_t groupCount;
    uint16_t signatures[OGCoreTLSHelloListLimit];
    size_t signatureCount;
    uint16_t shares[4];
    size_t shareCount;
    uint16_t versions[6];
    size_t versionCount;
    uint16_t compressions[4];
    size_t compressionCount;
    uint16_t settingsCodepoint;
    int offersNames;
    uint16_t grease[6];
    uint8_t random[32];
    uint8_t sessionID[32];
    size_t sessionIDLength;
    uint8_t concealedKind;
    uint8_t concealedConfig;
    uint8_t concealedKey[32];
    uint8_t concealedPayload[256];
    size_t concealedPayloadLength;
} OGCoreTLSHelloPlan;

typedef struct {
    const char *serverName;
    const char *const *names;
    size_t nameCount;
    const uint8_t *x25519;
    const uint8_t *hybrid;
    const uint8_t *p256;
    uint16_t retryGroup;
    const uint8_t *retryShare;
    size_t retryShareLength;
    const uint8_t *cookie;
    size_t cookieLength;
} OGCoreTLSHelloKeys;

OGCoreTLSProfile OGCoreTLSProfileNamed(const char *name);
int OGCoreTLSProfileModern(OGCoreTLSProfile profile);
int OGCoreTLSHelloPlanCreate(OGCoreTLSHelloPlan *plan, OGCoreTLSProfile profile);
int OGCoreTLSHelloPlanOffersCipher(const OGCoreTLSHelloPlan *plan, uint16_t cipher);
int OGCoreTLSHelloPlanOffersGroup(const OGCoreTLSHelloPlan *plan, uint16_t group);
int OGCoreTLSHelloPlanOffersShare(const OGCoreTLSHelloPlan *plan, uint16_t group);
int OGCoreTLSHelloPlanOffersExtension(const OGCoreTLSHelloPlan *plan, uint16_t type);
int OGCoreTLSHelloPlanOffersModern(const OGCoreTLSHelloPlan *plan);
uint8_t *OGCoreTLSHelloBuild(const OGCoreTLSHelloPlan *plan, const OGCoreTLSHelloKeys *keys, size_t *length, size_t *sessionIDOffset);

#ifdef __cplusplus
}
#endif

#endif
