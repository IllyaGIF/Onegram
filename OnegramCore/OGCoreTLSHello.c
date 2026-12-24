#include "OGCoreTLSHello.h"
#include <openssl/rand.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>

enum {
    OGCoreTLSGreasePlaceholder = 0x0a0a,
    OGCoreTLSGreaseCipher = 0,
    OGCoreTLSGreaseGroup,
    OGCoreTLSGreaseLeading,
    OGCoreTLSGreaseTrailing,
    OGCoreTLSGreaseVersion,
    OGCoreTLSGreaseSignature
};

typedef enum {
    OGCoreTLSFieldLeadingGrease = 1,
    OGCoreTLSFieldTrailingGrease,
    OGCoreTLSFieldServerName,
    OGCoreTLSFieldExtendedMaster,
    OGCoreTLSFieldRenegotiation,
    OGCoreTLSFieldGroups,
    OGCoreTLSFieldPointFormats,
    OGCoreTLSFieldTicket,
    OGCoreTLSFieldNames,
    OGCoreTLSFieldStatus,
    OGCoreTLSFieldSignatures,
    OGCoreTLSFieldTimestamps,
    OGCoreTLSFieldShares,
    OGCoreTLSFieldResumptionModes,
    OGCoreTLSFieldVersions,
    OGCoreTLSFieldCompression,
    OGCoreTLSFieldSettings,
    OGCoreTLSFieldAnchors,
    OGCoreTLSFieldConcealed,
    OGCoreTLSFieldPadding,
    OGCoreTLSFieldDelegated,
    OGCoreTLSFieldRecordLimit,
    OGCoreTLSFieldNextProtocol,
    OGCoreTLSFieldChannel
} OGCoreTLSField;

typedef struct {
    const uint16_t *ciphers;
    size_t cipherCount;
    const uint8_t *fields;
    size_t fieldCount;
    const uint16_t *groups;
    size_t groupCount;
    const uint16_t *signatures;
    size_t signatureCount;
    const uint16_t *shares;
    size_t shareCount;
    const uint16_t *versions;
    size_t versionCount;
    const uint16_t *compressions;
    size_t compressionCount;
    uint16_t settingsCodepoint;
    int shuffled;
    const uint16_t *concealedCiphers;
    size_t concealedCipherCount;
    const uint16_t *concealedLengths;
    size_t concealedLengthCount;
} OGCoreTLSTemplate;

typedef struct {
    uint8_t *data;
    size_t length;
    size_t capacity;
    int failed;
} OGCoreTLSWriter;

#define OG_TLS_COUNT(list) (sizeof(list) / sizeof((list)[0]))

static const uint16_t OGCoreTLSChromeCiphers[] = {
    0x0a0a, 0x1301, 0x1302, 0x1303, 0xc02b, 0xc02f, 0xc02c, 0xc030, 0xcca9, 0xcca8, 0xc013, 0xc014, 0x009c, 0x009d, 0x002f, 0x0035
};
static const uint8_t OGCoreTLSChromeFields[] = {
    OGCoreTLSFieldLeadingGrease, OGCoreTLSFieldServerName, OGCoreTLSFieldExtendedMaster, OGCoreTLSFieldRenegotiation,
    OGCoreTLSFieldGroups, OGCoreTLSFieldPointFormats, OGCoreTLSFieldTicket, OGCoreTLSFieldNames, OGCoreTLSFieldStatus,
    OGCoreTLSFieldSignatures, OGCoreTLSFieldTimestamps, OGCoreTLSFieldShares, OGCoreTLSFieldResumptionModes,
    OGCoreTLSFieldVersions, OGCoreTLSFieldCompression, OGCoreTLSFieldSettings, OGCoreTLSFieldAnchors,
    OGCoreTLSFieldConcealed, OGCoreTLSFieldTrailingGrease
};
static const uint16_t OGCoreTLSChromeGroups[] = {0x0a0a, 0x11ec, 0x001d, 0x0017, 0x0018};
static const uint16_t OGCoreTLSChromeSignatures[] = {
    0x0a0a, 0x0904, 0x0905, 0x0906, 0x0403, 0x0804, 0x0401, 0x0503, 0x0805, 0x0501, 0x0806, 0x0601
};
static const uint16_t OGCoreTLSHybridShares[] = {0x0a0a, 0x11ec, 0x001d};
static const uint16_t OGCoreTLSGreasedVersions[] = {0x0a0a, 0x0304, 0x0303};
static const uint16_t OGCoreTLSBrotli[] = {2};
static const uint16_t OGCoreTLSZlib[] = {1};
static const uint16_t OGCoreTLSZlibBrotli[] = {1, 2};
static const uint16_t OGCoreTLSChromeConcealedCiphers[] = {1};
static const uint16_t OGCoreTLSChromeConcealedLengths[] = {144, 176, 208, 240};

static const uint16_t OGCoreTLSFirefoxCiphers[] = {
    0x1301, 0x1303, 0x1302, 0xc02b, 0xc02f, 0xcca9, 0xcca8, 0xc02c, 0xc030, 0xc00a, 0xc009, 0xc013, 0xc014, 0x009c, 0x009d, 0x002f, 0x0035
};
static const uint8_t OGCoreTLSFirefoxFields[] = {
    OGCoreTLSFieldServerName, OGCoreTLSFieldExtendedMaster, OGCoreTLSFieldRenegotiation, OGCoreTLSFieldGroups,
    OGCoreTLSFieldPointFormats, OGCoreTLSFieldNames, OGCoreTLSFieldStatus, OGCoreTLSFieldDelegated,
    OGCoreTLSFieldTimestamps, OGCoreTLSFieldShares, OGCoreTLSFieldVersions, OGCoreTLSFieldSignatures,
    OGCoreTLSFieldRecordLimit, OGCoreTLSFieldCompression, OGCoreTLSFieldConcealed
};
static const uint16_t OGCoreTLSFirefoxGroups[] = {0x11ec, 0x001d, 0x0017, 0x0018, 0x0019, 0x0100, 0x0101};
static const uint16_t OGCoreTLSFirefoxSignatures[] = {
    0x0403, 0x0503, 0x0603, 0x0804, 0x0805, 0x0806, 0x0401, 0x0501, 0x0601, 0x0203, 0x0201
};
static const uint16_t OGCoreTLSFirefoxShares[] = {0x11ec, 0x001d, 0x0017};
static const uint16_t OGCoreTLSPlainVersions[] = {0x0304, 0x0303};
static const uint16_t OGCoreTLSFirefoxConcealedCiphers[] = {1, 3};
static const uint16_t OGCoreTLSFirefoxConcealedLengths[] = {239};

static const uint16_t OGCoreTLSSafariCiphers[] = {
    0x0a0a, 0x1302, 0x1303, 0x1301, 0xc02c, 0xc02b, 0xcca9, 0xc030, 0xc02f, 0xcca8, 0xc00a, 0xc009, 0xc014, 0xc013,
    0x009d, 0x009c, 0x0035, 0x002f, 0xc008, 0xc012, 0x000a
};
static const uint8_t OGCoreTLSSafariFields[] = {
    OGCoreTLSFieldLeadingGrease, OGCoreTLSFieldServerName, OGCoreTLSFieldExtendedMaster, OGCoreTLSFieldRenegotiation,
    OGCoreTLSFieldGroups, OGCoreTLSFieldPointFormats, OGCoreTLSFieldNames, OGCoreTLSFieldStatus, OGCoreTLSFieldSignatures,
    OGCoreTLSFieldTimestamps, OGCoreTLSFieldShares, OGCoreTLSFieldResumptionModes, OGCoreTLSFieldVersions,
    OGCoreTLSFieldCompression, OGCoreTLSFieldTrailingGrease
};
static const uint16_t OGCoreTLSSafariGroups[] = {0x0a0a, 0x11ec, 0x001d, 0x0017, 0x0018, 0x0019};
static const uint16_t OGCoreTLSSafariSignatures[] = {0x0403, 0x0804, 0x0401, 0x0503, 0x0805, 0x0805, 0x0501, 0x0806, 0x0601, 0x0201};

static const uint16_t OGCoreTLSIOSCiphers[] = {
    0x0a0a, 0x1301, 0x1302, 0x1303, 0xc02c, 0xc02b, 0xcca9, 0xc030, 0xc02f, 0xcca8, 0xc024, 0xc023, 0xc00a, 0xc009,
    0xc028, 0xc027, 0xc014, 0xc013, 0x009d, 0x009c, 0x003d, 0x003c, 0x0035, 0x002f, 0xc008, 0xc012, 0x000a
};
static const uint8_t OGCoreTLSIOSFields[] = {
    OGCoreTLSFieldLeadingGrease, OGCoreTLSFieldServerName, OGCoreTLSFieldExtendedMaster, OGCoreTLSFieldRenegotiation,
    OGCoreTLSFieldGroups, OGCoreTLSFieldPointFormats, OGCoreTLSFieldNames, OGCoreTLSFieldStatus, OGCoreTLSFieldSignatures,
    OGCoreTLSFieldTimestamps, OGCoreTLSFieldShares, OGCoreTLSFieldResumptionModes, OGCoreTLSFieldVersions,
    OGCoreTLSFieldTrailingGrease, OGCoreTLSFieldPadding
};
static const uint16_t OGCoreTLSIOSGroups[] = {0x0a0a, 0x001d, 0x0017, 0x0018, 0x0019};
static const uint16_t OGCoreTLSIOSSignatures[] = {0x0403, 0x0804, 0x0401, 0x0503, 0x0203, 0x0805, 0x0805, 0x0501, 0x0806, 0x0601, 0x0201};
static const uint16_t OGCoreTLSClassicShares[] = {0x0a0a, 0x001d};
static const uint16_t OGCoreTLSLegacyVersions[] = {0x0a0a, 0x0304, 0x0303, 0x0302, 0x0301};

static const uint16_t OGCoreTLSAndroidCiphers[] = {
    0xc02b, 0xc02c, 0xcca9, 0xc02f, 0xc030, 0xcca8, 0xc013, 0xc014, 0x009c, 0x009d, 0x002f, 0x0035
};
static const uint8_t OGCoreTLSAndroidFields[] = {
    OGCoreTLSFieldServerName, OGCoreTLSFieldExtendedMaster, OGCoreTLSFieldRenegotiation, OGCoreTLSFieldGroups,
    OGCoreTLSFieldPointFormats, OGCoreTLSFieldStatus, OGCoreTLSFieldSignatures
};
static const uint16_t OGCoreTLSAndroidGroups[] = {0x001d, 0x0017, 0x0018};
static const uint16_t OGCoreTLSAndroidSignatures[] = {0x0403, 0x0804, 0x0401, 0x0503, 0x0805, 0x0501, 0x0806, 0x0601, 0x0201};

static const uint8_t OGCoreTLSEdgeFields[] = {
    OGCoreTLSFieldLeadingGrease, OGCoreTLSFieldServerName, OGCoreTLSFieldExtendedMaster, OGCoreTLSFieldRenegotiation,
    OGCoreTLSFieldGroups, OGCoreTLSFieldPointFormats, OGCoreTLSFieldTicket, OGCoreTLSFieldNames, OGCoreTLSFieldStatus,
    OGCoreTLSFieldSignatures, OGCoreTLSFieldTimestamps, OGCoreTLSFieldShares, OGCoreTLSFieldResumptionModes,
    OGCoreTLSFieldVersions, OGCoreTLSFieldCompression, OGCoreTLSFieldTrailingGrease, OGCoreTLSFieldPadding
};
static const uint16_t OGCoreTLSEdgeGroups[] = {0x0a0a, 0x001d, 0x0017, 0x0018};
static const uint16_t OGCoreTLSEdgeSignatures[] = {0x0403, 0x0804, 0x0401, 0x0503, 0x0805, 0x0501, 0x0806, 0x0601};

static const uint16_t OGCoreTLS360Ciphers[] = {
    0xc00a, 0xc014, 0x0039, 0x006b, 0x0035, 0x003d, 0xc007, 0xc009, 0xc023, 0xc011, 0xc013, 0xc027, 0x0033, 0x0067,
    0x0032, 0x0005, 0x0004, 0x002f, 0x003c, 0x000a
};
static const uint8_t OGCoreTLS360Fields[] = {
    OGCoreTLSFieldServerName, OGCoreTLSFieldRenegotiation, OGCoreTLSFieldGroups, OGCoreTLSFieldPointFormats,
    OGCoreTLSFieldTicket, OGCoreTLSFieldNextProtocol, OGCoreTLSFieldNames, OGCoreTLSFieldChannel, OGCoreTLSFieldStatus,
    OGCoreTLSFieldSignatures
};
static const uint16_t OGCoreTLS360Groups[] = {0x0017, 0x0018, 0x0019};
static const uint16_t OGCoreTLS360Signatures[] = {0x0401, 0x0501, 0x0201, 0x0403, 0x0503, 0x0203, 0x0402, 0x0202};

static const uint8_t OGCoreTLSQQFields[] = {
    OGCoreTLSFieldLeadingGrease, OGCoreTLSFieldServerName, OGCoreTLSFieldExtendedMaster, OGCoreTLSFieldRenegotiation,
    OGCoreTLSFieldGroups, OGCoreTLSFieldPointFormats, OGCoreTLSFieldTicket, OGCoreTLSFieldNames, OGCoreTLSFieldStatus,
    OGCoreTLSFieldSignatures, OGCoreTLSFieldTimestamps, OGCoreTLSFieldShares, OGCoreTLSFieldResumptionModes,
    OGCoreTLSFieldVersions, OGCoreTLSFieldCompression, OGCoreTLSFieldSettings, OGCoreTLSFieldTrailingGrease,
    OGCoreTLSFieldPadding
};

static const uint8_t OGCoreTLSAnchors[] = {
    5, 0x82, 0xdf, 0x13, 0x02, 0x01, 5, 0x82, 0xdf, 0x13, 0x02, 0x06, 5, 0x82, 0xdf, 0x13, 0x02, 0x0d,
    5, 0x82, 0xdf, 0x13, 0x02, 0x0e, 5, 0x82, 0xdf, 0x13, 0x02, 0x0f, 5, 0x82, 0xdf, 0x13, 0x02, 0x12,
    5, 0x82, 0xdf, 0x13, 0x02, 0x13, 5, 0x82, 0xdf, 0x13, 0x02, 0x14,
    8, 0x83, 0x9a, 0x64, 0x8c, 0x9b, 0x2d, 0x01, 0x07, 8, 0x83, 0x9a, 0x64, 0x8c, 0x9b, 0x2d, 0x01, 0x08,
    8, 0x83, 0x9a, 0x64, 0x8c, 0x9b, 0x2d, 0x01, 0x09, 8, 0x83, 0x9a, 0x64, 0x8c, 0x9b, 0x2d, 0x01, 0x0a,
    8, 0x83, 0x9a, 0x64, 0x8c, 0x9b, 0x2d, 0x01, 0x0b, 8, 0x83, 0x9a, 0x64, 0x8c, 0x9b, 0x2d, 0x01, 0x0c,
    8, 0x83, 0x9a, 0x64, 0x8c, 0x9b, 0x2d, 0x01, 0x0d, 8, 0x83, 0x9a, 0x64, 0x8c, 0x9b, 0x2d, 0x01, 0x12,
    8, 0x83, 0x9a, 0x64, 0x8c, 0x9b, 0x2d, 0x01, 0x13,
    4, 0xd6, 0x79, 0x09, 0x01, 4, 0xd6, 0x79, 0x09, 0x04, 4, 0xd6, 0x79, 0x09, 0x05, 4, 0xd6, 0x79, 0x09, 0x06,
    4, 0xd6, 0x79, 0x09, 0x07, 4, 0xd6, 0x79, 0x09, 0x08, 4, 0xd6, 0x79, 0x09, 0x0a, 4, 0xd6, 0x79, 0x09, 0x0b,
    4, 0xd6, 0x79, 0x09, 0x0c, 4, 0xd6, 0x79, 0x09, 0x0d, 4, 0xd6, 0x79, 0x09, 0x0f
};

static const uint16_t OGCoreTLSDelegatedSignatures[] = {0x0403, 0x0503, 0x0603, 0x0203};

#define OG_TLS_LIST(list) list, OG_TLS_COUNT(list)

static const OGCoreTLSTemplate OGCoreTLSTemplates[OGCoreTLSProfileRandomized] = {
    {OG_TLS_LIST(OGCoreTLSChromeCiphers), OG_TLS_LIST(OGCoreTLSChromeFields), OG_TLS_LIST(OGCoreTLSChromeGroups),
     OG_TLS_LIST(OGCoreTLSChromeSignatures), OG_TLS_LIST(OGCoreTLSHybridShares), OG_TLS_LIST(OGCoreTLSGreasedVersions),
     OG_TLS_LIST(OGCoreTLSBrotli), 17613, 1, OG_TLS_LIST(OGCoreTLSChromeConcealedCiphers), OG_TLS_LIST(OGCoreTLSChromeConcealedLengths)},
    {OG_TLS_LIST(OGCoreTLSFirefoxCiphers), OG_TLS_LIST(OGCoreTLSFirefoxFields), OG_TLS_LIST(OGCoreTLSFirefoxGroups),
     OG_TLS_LIST(OGCoreTLSFirefoxSignatures), OG_TLS_LIST(OGCoreTLSFirefoxShares), OG_TLS_LIST(OGCoreTLSPlainVersions),
     OG_TLS_LIST(OGCoreTLSZlibBrotli), 0, 0, OG_TLS_LIST(OGCoreTLSFirefoxConcealedCiphers), OG_TLS_LIST(OGCoreTLSFirefoxConcealedLengths)},
    {OG_TLS_LIST(OGCoreTLSSafariCiphers), OG_TLS_LIST(OGCoreTLSSafariFields), OG_TLS_LIST(OGCoreTLSSafariGroups),
     OG_TLS_LIST(OGCoreTLSSafariSignatures), OG_TLS_LIST(OGCoreTLSHybridShares), OG_TLS_LIST(OGCoreTLSGreasedVersions),
     OG_TLS_LIST(OGCoreTLSZlib), 0, 0, NULL, 0, NULL, 0},
    {OG_TLS_LIST(OGCoreTLSIOSCiphers), OG_TLS_LIST(OGCoreTLSIOSFields), OG_TLS_LIST(OGCoreTLSIOSGroups),
     OG_TLS_LIST(OGCoreTLSIOSSignatures), OG_TLS_LIST(OGCoreTLSClassicShares), OG_TLS_LIST(OGCoreTLSLegacyVersions),
     NULL, 0, 0, 0, NULL, 0, NULL, 0},
    {OG_TLS_LIST(OGCoreTLSAndroidCiphers), OG_TLS_LIST(OGCoreTLSAndroidFields), OG_TLS_LIST(OGCoreTLSAndroidGroups),
     OG_TLS_LIST(OGCoreTLSAndroidSignatures), NULL, 0, NULL, 0, NULL, 0, 0, 0, NULL, 0, NULL, 0},
    {OG_TLS_LIST(OGCoreTLSChromeCiphers), OG_TLS_LIST(OGCoreTLSEdgeFields), OG_TLS_LIST(OGCoreTLSEdgeGroups),
     OG_TLS_LIST(OGCoreTLSEdgeSignatures), OG_TLS_LIST(OGCoreTLSClassicShares), OG_TLS_LIST(OGCoreTLSLegacyVersions),
     OG_TLS_LIST(OGCoreTLSBrotli), 0, 0, NULL, 0, NULL, 0},
    {OG_TLS_LIST(OGCoreTLS360Ciphers), OG_TLS_LIST(OGCoreTLS360Fields), OG_TLS_LIST(OGCoreTLS360Groups),
     OG_TLS_LIST(OGCoreTLS360Signatures), NULL, 0, NULL, 0, NULL, 0, 0, 0, NULL, 0, NULL, 0},
    {OG_TLS_LIST(OGCoreTLSChromeCiphers), OG_TLS_LIST(OGCoreTLSQQFields), OG_TLS_LIST(OGCoreTLSEdgeGroups),
     OG_TLS_LIST(OGCoreTLSEdgeSignatures), OG_TLS_LIST(OGCoreTLSClassicShares), OG_TLS_LIST(OGCoreTLSLegacyVersions),
     OG_TLS_LIST(OGCoreTLSBrotli), 17513, 0, NULL, 0, NULL, 0}
};

static OGCoreTLSProfile OGCoreTLSSessionProfile;
static pthread_once_t OGCoreTLSSessionProfileOnce = PTHREAD_ONCE_INIT;

static uint32_t OGCoreTLSRandomBelow(uint32_t limit)
{
    uint32_t value = 0, ceiling;
    if (limit < 2) return 0;
    ceiling = 0xffffffffU - 0xffffffffU % limit;
    do {
        if (RAND_bytes((unsigned char *)&value, sizeof(value)) != 1) return 0;
    } while (value >= ceiling);
    return value % limit;
}

static void OGCoreTLSChooseSessionProfile(void)
{
    static const OGCoreTLSProfile candidates[] = {
        OGCoreTLSProfileChrome, OGCoreTLSProfileFirefox, OGCoreTLSProfileSafari, OGCoreTLSProfileIOS, OGCoreTLSProfileEdge, OGCoreTLSProfileQQ
    };
    OGCoreTLSSessionProfile = candidates[OGCoreTLSRandomBelow(OG_TLS_COUNT(candidates))];
}

OGCoreTLSProfile OGCoreTLSProfileNamed(const char *name)
{
    if (!name || !name[0] || !strcasecmp(name, "chrome")) return OGCoreTLSProfileChrome;
    if (!strcasecmp(name, "firefox")) return OGCoreTLSProfileFirefox;
    if (!strcasecmp(name, "safari")) return OGCoreTLSProfileSafari;
    if (!strcasecmp(name, "ios")) return OGCoreTLSProfileIOS;
    if (!strcasecmp(name, "android")) return OGCoreTLSProfileAndroid;
    if (!strcasecmp(name, "edge")) return OGCoreTLSProfileEdge;
    if (!strcasecmp(name, "360")) return OGCoreTLSProfile360;
    if (!strcasecmp(name, "qq")) return OGCoreTLSProfileQQ;
    if (!strcasecmp(name, "randomized") || !strcasecmp(name, "randomizednoalpn")) return OGCoreTLSProfileRandomized;
    if (!strcasecmp(name, "random")) {
        pthread_once(&OGCoreTLSSessionProfileOnce, OGCoreTLSChooseSessionProfile);
        return OGCoreTLSSessionProfile;
    }
    return OGCoreTLSProfileChrome;
}

int OGCoreTLSProfileModern(OGCoreTLSProfile profile)
{
    return profile != OGCoreTLSProfileAndroid && profile != OGCoreTLSProfile360;
}

static void OGCoreTLSShuffle16(uint16_t *values, size_t count)
{
    for (size_t i = count; i > 1; i--) {
        size_t j = OGCoreTLSRandomBelow((uint32_t)i);
        uint16_t swap = values[i - 1];
        values[i - 1] = values[j];
        values[j] = swap;
    }
}

static void OGCoreTLSShuffle8(uint8_t *values, size_t count)
{
    for (size_t i = count; i > 1; i--) {
        size_t j = OGCoreTLSRandomBelow((uint32_t)i);
        uint8_t swap = values[i - 1];
        values[i - 1] = values[j];
        values[j] = swap;
    }
}

static void OGCoreTLSPlanRandomized(OGCoreTLSHelloPlan *plan)
{
    static const uint16_t modern[] = {0x1301, 0x1302, 0x1303};
    static const uint16_t required[] = {0xc02b, 0xc02f};
    static const uint16_t optional[] = {0xc02c, 0xc030, 0xcca9, 0xcca8, 0xc013, 0xc014, 0xc009, 0xc00a, 0x009c, 0x009d, 0x002f, 0x0035};
    static const uint16_t curves[] = {0x0017, 0x0018, 0x0019};
    static const uint16_t signatures[] = {0x0403, 0x0804, 0x0401, 0x0503, 0x0805, 0x0501, 0x0806, 0x0601, 0x0603, 0x0807};
    static const uint8_t mandatory[] = {
        OGCoreTLSFieldServerName, OGCoreTLSFieldExtendedMaster, OGCoreTLSFieldRenegotiation, OGCoreTLSFieldGroups,
        OGCoreTLSFieldSignatures, OGCoreTLSFieldShares, OGCoreTLSFieldVersions, OGCoreTLSFieldResumptionModes, OGCoreTLSFieldNames
    };
    static const uint8_t elective[] = {
        OGCoreTLSFieldPointFormats, OGCoreTLSFieldTicket, OGCoreTLSFieldStatus, OGCoreTLSFieldTimestamps
    };
    uint16_t pool[OG_TLS_COUNT(optional)];
    size_t legacyStart, kept;
    memcpy(plan->ciphers, modern, sizeof(modern));
    OGCoreTLSShuffle16(plan->ciphers, OG_TLS_COUNT(modern));
    plan->cipherCount = OG_TLS_COUNT(modern);
    legacyStart = plan->cipherCount;
    memcpy(plan->ciphers + plan->cipherCount, required, sizeof(required));
    plan->cipherCount += OG_TLS_COUNT(required);
    memcpy(pool, optional, sizeof(optional));
    OGCoreTLSShuffle16(pool, OG_TLS_COUNT(optional));
    kept = 2 + OGCoreTLSRandomBelow((uint32_t)OG_TLS_COUNT(optional) - 1);
    memcpy(plan->ciphers + plan->cipherCount, pool, kept * sizeof(uint16_t));
    plan->cipherCount += kept;
    OGCoreTLSShuffle16(plan->ciphers + legacyStart, plan->cipherCount - legacyStart);
    plan->groups[0] = OGCoreTLSGroupX25519;
    memcpy(pool, curves, sizeof(curves));
    OGCoreTLSShuffle16(pool, OG_TLS_COUNT(curves));
    kept = 1 + OGCoreTLSRandomBelow((uint32_t)OG_TLS_COUNT(curves));
    memcpy(plan->groups + 1, pool, kept * sizeof(uint16_t));
    plan->groupCount = 1 + kept;
    memcpy(plan->signatures, signatures, sizeof(signatures));
    plan->signatureCount = 8 + OGCoreTLSRandomBelow(3);
    OGCoreTLSShuffle16(plan->signatures + 1, plan->signatureCount - 1);
    plan->shares[0] = OGCoreTLSGroupX25519;
    plan->shareCount = 1;
    plan->versions[0] = 0x0304;
    plan->versions[1] = 0x0303;
    plan->versionCount = 2;
    memcpy(plan->extensions, mandatory, sizeof(mandatory));
    plan->extensionCount = OG_TLS_COUNT(mandatory);
    for (size_t i = 0; i < OG_TLS_COUNT(elective); i++) {
        if (OGCoreTLSRandomBelow(2)) plan->extensions[plan->extensionCount++] = elective[i];
    }
    OGCoreTLSShuffle8(plan->extensions, plan->extensionCount);
    if (OGCoreTLSRandomBelow(2)) plan->extensions[plan->extensionCount++] = OGCoreTLSFieldPadding;
    plan->offersNames = 1;
}

static size_t OGCoreTLSPlanAdopt(uint16_t *target, const uint16_t *source, size_t count)
{
    if (count > 0) {
        memcpy(target, source, count * sizeof(uint16_t));
    }
    return count;
}

int OGCoreTLSHelloPlanCreate(OGCoreTLSHelloPlan *plan, OGCoreTLSProfile profile)
{
    uint8_t seeds[6];
    memset(plan, 0, sizeof(*plan));
    if (profile < 0 || profile >= OGCoreTLSProfileCount) profile = OGCoreTLSProfileChrome;
    plan->profile = profile;
    if (RAND_bytes(plan->random, sizeof(plan->random)) != 1 || RAND_bytes(plan->sessionID, sizeof(plan->sessionID)) != 1 ||
        RAND_bytes(seeds, sizeof(seeds)) != 1) return 0;
    for (size_t i = 0; i < sizeof(seeds); i++) plan->grease[i] = (uint16_t)(((seeds[i] & 0xf0) | 0x0a) * 0x0101);
    if (plan->grease[OGCoreTLSGreaseTrailing] == plan->grease[OGCoreTLSGreaseLeading]) plan->grease[OGCoreTLSGreaseTrailing] ^= 0x1010;
    if (profile == OGCoreTLSProfileRandomized) {
        OGCoreTLSPlanRandomized(plan);
    } else {
        const OGCoreTLSTemplate *source = &OGCoreTLSTemplates[profile];
        plan->cipherCount = OGCoreTLSPlanAdopt(plan->ciphers, source->ciphers, source->cipherCount);
        memcpy(plan->extensions, source->fields, source->fieldCount);
        plan->extensionCount = source->fieldCount;
        plan->groupCount = OGCoreTLSPlanAdopt(plan->groups, source->groups, source->groupCount);
        plan->signatureCount = OGCoreTLSPlanAdopt(plan->signatures, source->signatures, source->signatureCount);
        plan->shareCount = OGCoreTLSPlanAdopt(plan->shares, source->shares, source->shareCount);
        plan->versionCount = OGCoreTLSPlanAdopt(plan->versions, source->versions, source->versionCount);
        plan->compressionCount = OGCoreTLSPlanAdopt(plan->compressions, source->compressions, source->compressionCount);
        plan->settingsCodepoint = source->settingsCodepoint;
        if (source->shuffled) {
            size_t first = 0, last = plan->extensionCount;
            while (first < last && plan->extensions[first] == OGCoreTLSFieldLeadingGrease) first++;
            while (last > first && (plan->extensions[last - 1] == OGCoreTLSFieldTrailingGrease || plan->extensions[last - 1] == OGCoreTLSFieldPadding)) last--;
            OGCoreTLSShuffle8(plan->extensions + first, last - first);
        }
        if (source->concealedCipherCount) {
            plan->concealedKind = (uint8_t)source->concealedCiphers[OGCoreTLSRandomBelow((uint32_t)source->concealedCipherCount)];
            plan->concealedPayloadLength = source->concealedLengths[OGCoreTLSRandomBelow((uint32_t)source->concealedLengthCount)];
            if (RAND_bytes(&plan->concealedConfig, 1) != 1 || RAND_bytes(plan->concealedKey, sizeof(plan->concealedKey)) != 1 ||
                RAND_bytes(plan->concealedPayload, (int)plan->concealedPayloadLength) != 1) return 0;
        }
        for (size_t i = 0; i < plan->extensionCount; i++) {
            if (plan->extensions[i] == OGCoreTLSFieldNames) plan->offersNames = 1;
        }
    }
    plan->sessionIDLength = plan->versionCount ? sizeof(plan->sessionID) : 0;
    return 1;
}

int OGCoreTLSHelloPlanOffersCipher(const OGCoreTLSHelloPlan *plan, uint16_t cipher)
{
    for (size_t i = 0; i < plan->cipherCount; i++) {
        if (plan->ciphers[i] == cipher && cipher != OGCoreTLSGreasePlaceholder) return 1;
    }
    return 0;
}

int OGCoreTLSHelloPlanOffersGroup(const OGCoreTLSHelloPlan *plan, uint16_t group)
{
    for (size_t i = 0; i < plan->groupCount; i++) {
        if (plan->groups[i] == group && group != OGCoreTLSGreasePlaceholder) return 1;
    }
    return 0;
}

int OGCoreTLSHelloPlanOffersShare(const OGCoreTLSHelloPlan *plan, uint16_t group)
{
    for (size_t i = 0; i < plan->shareCount; i++) {
        if (plan->shares[i] == group && group != OGCoreTLSGreasePlaceholder) return 1;
    }
    return 0;
}

int OGCoreTLSHelloPlanOffersModern(const OGCoreTLSHelloPlan *plan)
{
    for (size_t i = 0; i < plan->versionCount; i++) {
        if (plan->versions[i] == 0x0304) return 1;
    }
    return 0;
}

static uint16_t OGCoreTLSFieldType(const OGCoreTLSHelloPlan *plan, uint8_t field)
{
    switch (field) {
        case OGCoreTLSFieldLeadingGrease: return plan->grease[OGCoreTLSGreaseLeading];
        case OGCoreTLSFieldTrailingGrease: return plan->grease[OGCoreTLSGreaseTrailing];
        case OGCoreTLSFieldServerName: return 0;
        case OGCoreTLSFieldExtendedMaster: return 23;
        case OGCoreTLSFieldRenegotiation: return 0xff01;
        case OGCoreTLSFieldGroups: return 10;
        case OGCoreTLSFieldPointFormats: return 11;
        case OGCoreTLSFieldTicket: return 35;
        case OGCoreTLSFieldNames: return 16;
        case OGCoreTLSFieldStatus: return 5;
        case OGCoreTLSFieldSignatures: return 13;
        case OGCoreTLSFieldTimestamps: return 18;
        case OGCoreTLSFieldShares: return 51;
        case OGCoreTLSFieldResumptionModes: return 45;
        case OGCoreTLSFieldVersions: return 43;
        case OGCoreTLSFieldCompression: return 27;
        case OGCoreTLSFieldSettings: return plan->settingsCodepoint;
        case OGCoreTLSFieldAnchors: return 0xca34;
        case OGCoreTLSFieldConcealed: return 0xfe0d;
        case OGCoreTLSFieldPadding: return 21;
        case OGCoreTLSFieldDelegated: return 34;
        case OGCoreTLSFieldRecordLimit: return 28;
        case OGCoreTLSFieldNextProtocol: return 13172;
        default: return 30031;
    }
}

int OGCoreTLSHelloPlanOffersExtension(const OGCoreTLSHelloPlan *plan, uint16_t type)
{
    for (size_t i = 0; i < plan->extensionCount; i++) {
        uint8_t field = plan->extensions[i];
        if (field != OGCoreTLSFieldLeadingGrease && field != OGCoreTLSFieldTrailingGrease && OGCoreTLSFieldType(plan, field) == type) return 1;
    }
    return 0;
}

static void OGCoreTLSPut(OGCoreTLSWriter *writer, const void *bytes, size_t length)
{
    if (writer->failed) return;
    if (writer->length + length > writer->capacity) {
        size_t capacity = writer->capacity ? writer->capacity : 1024;
        uint8_t *data;
        while (capacity < writer->length + length) capacity *= 2;
        data = realloc(writer->data, capacity);
        if (!data) {
            writer->failed = 1;
            return;
        }
        writer->data = data;
        writer->capacity = capacity;
    }
    if (length) memcpy(writer->data + writer->length, bytes, length);
    writer->length += length;
}

static void OGCoreTLSPut8(OGCoreTLSWriter *writer, uint8_t value)
{
    OGCoreTLSPut(writer, &value, 1);
}

static void OGCoreTLSPut16(OGCoreTLSWriter *writer, uint16_t value)
{
    uint8_t bytes[2] = {(uint8_t)(value >> 8), (uint8_t)value};
    OGCoreTLSPut(writer, bytes, 2);
}

static void OGCoreTLSPutZeros(OGCoreTLSWriter *writer, size_t count)
{
    static const uint8_t zeros[64] = {0};
    while (count) {
        size_t chunk = count < sizeof(zeros) ? count : sizeof(zeros);
        OGCoreTLSPut(writer, zeros, chunk);
        count -= chunk;
    }
}

static size_t OGCoreTLSOpen16(OGCoreTLSWriter *writer)
{
    OGCoreTLSPut16(writer, 0);
    return writer->length;
}

static void OGCoreTLSClose16(OGCoreTLSWriter *writer, size_t mark)
{
    size_t length;
    if (writer->failed) return;
    length = writer->length - mark;
    if (length > 0xffff) {
        writer->failed = 1;
        return;
    }
    writer->data[mark - 2] = (uint8_t)(length >> 8);
    writer->data[mark - 1] = (uint8_t)length;
}

static void OGCoreTLSPutList16(OGCoreTLSWriter *writer, const uint16_t *values, size_t count, uint16_t grease)
{
    for (size_t i = 0; i < count; i++) OGCoreTLSPut16(writer, values[i] == OGCoreTLSGreasePlaceholder ? grease : values[i]);
}

static int OGCoreTLSNamesInclude(const OGCoreTLSHelloKeys *keys, const char *name)
{
    for (size_t i = 0; i < keys->nameCount; i++) {
        if (strcmp(keys->names[i], name) == 0) return 1;
    }
    return 0;
}

static void OGCoreTLSPutNames(OGCoreTLSWriter *writer, const OGCoreTLSHelloKeys *keys)
{
    size_t list = OGCoreTLSOpen16(writer);
    for (size_t i = 0; i < keys->nameCount; i++) {
        size_t length = strlen(keys->names[i]);
        OGCoreTLSPut8(writer, (uint8_t)length);
        OGCoreTLSPut(writer, keys->names[i], length);
    }
    OGCoreTLSClose16(writer, list);
}

static void OGCoreTLSPutShare(OGCoreTLSWriter *writer, uint16_t group, const uint8_t *first, size_t firstLength, const uint8_t *second, size_t secondLength)
{
    OGCoreTLSPut16(writer, group);
    OGCoreTLSPut16(writer, (uint16_t)(firstLength + secondLength));
    OGCoreTLSPut(writer, first, firstLength);
    OGCoreTLSPut(writer, second, secondLength);
}

static void OGCoreTLSPutShares(OGCoreTLSWriter *writer, const OGCoreTLSHelloPlan *plan, const OGCoreTLSHelloKeys *keys)
{
    size_t list = OGCoreTLSOpen16(writer);
    if (keys->retryGroup) {
        OGCoreTLSPutShare(writer, keys->retryGroup, keys->retryShare, keys->retryShareLength, NULL, 0);
    } else {
        for (size_t i = 0; i < plan->shareCount; i++) {
            static const uint8_t placeholder = 0;
            uint16_t group = plan->shares[i];
            if (group == OGCoreTLSGreasePlaceholder) OGCoreTLSPutShare(writer, plan->grease[OGCoreTLSGreaseGroup], &placeholder, 1, NULL, 0);
            else if (group == OGCoreTLSGroupHybrid) OGCoreTLSPutShare(writer, group, keys->hybrid, 1184, keys->x25519, 32);
            else if (group == OGCoreTLSGroupX25519) OGCoreTLSPutShare(writer, group, keys->x25519, 32, NULL, 0);
            else if (group == OGCoreTLSGroupP256) OGCoreTLSPutShare(writer, group, keys->p256, 65, NULL, 0);
        }
    }
    OGCoreTLSClose16(writer, list);
}

static int OGCoreTLSNumericHost(const char *host)
{
    int digitsOnly = 1;
    if (strchr(host, ':')) return 1;
    for (const char *cursor = host; *cursor; cursor++) {
        if ((*cursor < '0' || *cursor > '9') && *cursor != '.') digitsOnly = 0;
    }
    return digitsOnly;
}

static int OGCoreTLSFieldPresent(const OGCoreTLSHelloPlan *plan, const OGCoreTLSHelloKeys *keys, uint8_t field)
{
    switch (field) {
        case OGCoreTLSFieldServerName: return keys->serverName && keys->serverName[0] && !OGCoreTLSNumericHost(keys->serverName);
        case OGCoreTLSFieldNames: return keys->nameCount > 0;
        case OGCoreTLSFieldSettings: return OGCoreTLSNamesInclude(keys, "h2");
        case OGCoreTLSFieldShares: return plan->shareCount > 0;
        case OGCoreTLSFieldVersions: return plan->versionCount > 0;
        case OGCoreTLSFieldCompression: return plan->compressionCount > 0;
        default: return 1;
    }
}

static void OGCoreTLSPutField(OGCoreTLSWriter *writer, const OGCoreTLSHelloPlan *plan, const OGCoreTLSHelloKeys *keys, uint8_t field, size_t paddingBase)
{
    size_t body, list;
    if (!OGCoreTLSFieldPresent(plan, keys, field)) return;
    if (field == OGCoreTLSFieldPadding) {
        size_t unpadded = paddingBase + writer->length;
        size_t padding;
        if (unpadded <= 0xff || unpadded >= 0x200) return;
        padding = 0x200 - unpadded;
        padding = padding >= 5 ? padding - 4 : 1;
        OGCoreTLSPut16(writer, 21);
        OGCoreTLSPut16(writer, (uint16_t)padding);
        OGCoreTLSPutZeros(writer, padding);
        return;
    }
    OGCoreTLSPut16(writer, OGCoreTLSFieldType(plan, field));
    body = OGCoreTLSOpen16(writer);
    switch (field) {
        case OGCoreTLSFieldTrailingGrease:
            OGCoreTLSPut8(writer, 0);
            break;
        case OGCoreTLSFieldServerName:
            list = OGCoreTLSOpen16(writer);
            OGCoreTLSPut8(writer, 0);
            OGCoreTLSPut16(writer, (uint16_t)strlen(keys->serverName));
            OGCoreTLSPut(writer, keys->serverName, strlen(keys->serverName));
            OGCoreTLSClose16(writer, list);
            break;
        case OGCoreTLSFieldRenegotiation:
            OGCoreTLSPut8(writer, 0);
            break;
        case OGCoreTLSFieldGroups:
            list = OGCoreTLSOpen16(writer);
            OGCoreTLSPutList16(writer, plan->groups, plan->groupCount, plan->grease[OGCoreTLSGreaseGroup]);
            OGCoreTLSClose16(writer, list);
            break;
        case OGCoreTLSFieldPointFormats:
            OGCoreTLSPut8(writer, 1);
            OGCoreTLSPut8(writer, 0);
            break;
        case OGCoreTLSFieldNames:
            OGCoreTLSPutNames(writer, keys);
            break;
        case OGCoreTLSFieldStatus:
            OGCoreTLSPut8(writer, 1);
            OGCoreTLSPutZeros(writer, 4);
            break;
        case OGCoreTLSFieldSignatures:
            list = OGCoreTLSOpen16(writer);
            OGCoreTLSPutList16(writer, plan->signatures, plan->signatureCount, plan->grease[OGCoreTLSGreaseSignature]);
            OGCoreTLSClose16(writer, list);
            break;
        case OGCoreTLSFieldShares:
            OGCoreTLSPutShares(writer, plan, keys);
            break;
        case OGCoreTLSFieldResumptionModes:
            OGCoreTLSPut8(writer, 1);
            OGCoreTLSPut8(writer, 1);
            break;
        case OGCoreTLSFieldVersions:
            OGCoreTLSPut8(writer, (uint8_t)(plan->versionCount * 2));
            OGCoreTLSPutList16(writer, plan->versions, plan->versionCount, plan->grease[OGCoreTLSGreaseVersion]);
            break;
        case OGCoreTLSFieldCompression:
            OGCoreTLSPut8(writer, (uint8_t)(plan->compressionCount * 2));
            OGCoreTLSPutList16(writer, plan->compressions, plan->compressionCount, 0);
            break;
        case OGCoreTLSFieldSettings:
            list = OGCoreTLSOpen16(writer);
            OGCoreTLSPut8(writer, 2);
            OGCoreTLSPut(writer, "h2", 2);
            OGCoreTLSClose16(writer, list);
            break;
        case OGCoreTLSFieldAnchors:
            OGCoreTLSPut16(writer, (uint16_t)sizeof(OGCoreTLSAnchors));
            OGCoreTLSPut(writer, OGCoreTLSAnchors, sizeof(OGCoreTLSAnchors));
            break;
        case OGCoreTLSFieldConcealed:
            OGCoreTLSPut8(writer, 0);
            OGCoreTLSPut16(writer, 1);
            OGCoreTLSPut16(writer, plan->concealedKind);
            OGCoreTLSPut8(writer, plan->concealedConfig);
            OGCoreTLSPut16(writer, (uint16_t)sizeof(plan->concealedKey));
            OGCoreTLSPut(writer, plan->concealedKey, sizeof(plan->concealedKey));
            OGCoreTLSPut16(writer, (uint16_t)plan->concealedPayloadLength);
            OGCoreTLSPut(writer, plan->concealedPayload, plan->concealedPayloadLength);
            break;
        case OGCoreTLSFieldDelegated:
            list = OGCoreTLSOpen16(writer);
            OGCoreTLSPutList16(writer, OGCoreTLSDelegatedSignatures, OG_TLS_COUNT(OGCoreTLSDelegatedSignatures), 0);
            OGCoreTLSClose16(writer, list);
            break;
        case OGCoreTLSFieldRecordLimit:
            OGCoreTLSPut16(writer, 0x4001);
            break;
        default:
            break;
    }
    OGCoreTLSClose16(writer, body);
}

uint8_t *OGCoreTLSHelloBuild(const OGCoreTLSHelloPlan *plan, const OGCoreTLSHelloKeys *keys, size_t *length, size_t *sessionIDOffset)
{
    OGCoreTLSWriter head = {NULL, 0, 0, 0}, fields = {NULL, 0, 0, 0}, message = {NULL, 0, 0, 0};
    int namesWritten = 0;
    if (keys->nameCount > OGCoreTLSHelloNameLimit || keys->cookieLength > OGCoreTLSHelloCookieLimit ||
        (keys->serverName && strlen(keys->serverName) > 253)) return NULL;
    for (size_t i = 0; i < keys->nameCount; i++) {
        size_t nameLength = strlen(keys->names[i]);
        if (!nameLength || nameLength > 255) return NULL;
    }
    OGCoreTLSPut16(&head, 0x0303);
    OGCoreTLSPut(&head, plan->random, sizeof(plan->random));
    OGCoreTLSPut8(&head, (uint8_t)plan->sessionIDLength);
    *sessionIDOffset = 4 + head.length;
    OGCoreTLSPut(&head, plan->sessionID, plan->sessionIDLength);
    OGCoreTLSPut16(&head, (uint16_t)(plan->cipherCount * 2));
    OGCoreTLSPutList16(&head, plan->ciphers, plan->cipherCount, plan->grease[OGCoreTLSGreaseCipher]);
    OGCoreTLSPut8(&head, 1);
    OGCoreTLSPut8(&head, 0);
    for (size_t i = 0; i < plan->extensionCount; i++) {
        uint8_t field = plan->extensions[i];
        int closing = field == OGCoreTLSFieldTrailingGrease || field == OGCoreTLSFieldPadding;
        if (closing && !namesWritten && !plan->offersNames && keys->nameCount) {
            OGCoreTLSPutField(&fields, plan, keys, OGCoreTLSFieldNames, 0);
            namesWritten = 1;
        }
        OGCoreTLSPutField(&fields, plan, keys, field, 4 + head.length + 2);
        if (field == OGCoreTLSFieldVersions && keys->cookieLength) {
            size_t body;
            OGCoreTLSPut16(&fields, 44);
            body = OGCoreTLSOpen16(&fields);
            OGCoreTLSPut16(&fields, (uint16_t)keys->cookieLength);
            OGCoreTLSPut(&fields, keys->cookie, keys->cookieLength);
            OGCoreTLSClose16(&fields, body);
        }
    }
    if (!namesWritten && !plan->offersNames && keys->nameCount) OGCoreTLSPutField(&fields, plan, keys, OGCoreTLSFieldNames, 0);
    OGCoreTLSPut8(&message, 1);
    OGCoreTLSPut8(&message, (uint8_t)((head.length + 2 + fields.length) >> 16));
    OGCoreTLSPut8(&message, (uint8_t)((head.length + 2 + fields.length) >> 8));
    OGCoreTLSPut8(&message, (uint8_t)(head.length + 2 + fields.length));
    OGCoreTLSPut(&message, head.data, head.length);
    OGCoreTLSPut16(&message, (uint16_t)fields.length);
    OGCoreTLSPut(&message, fields.data, fields.length);
    if (head.failed || fields.failed || message.failed || fields.length > 0xffff) {
        free(head.data);
        free(fields.data);
        free(message.data);
        return NULL;
    }
    free(head.data);
    free(fields.data);
    *length = message.length;
    return message.data;
}
