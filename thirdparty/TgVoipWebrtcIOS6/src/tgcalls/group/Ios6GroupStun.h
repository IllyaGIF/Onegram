#ifndef TGCALLS_GROUP_IOS6_GROUP_STUN_H
#define TGCALLS_GROUP_IOS6_GROUP_STUN_H

#include <stddef.h>
#include <stdint.h>
#include <string>
#include <vector>

namespace tgcalls {
namespace group {

enum {
    kStunBindingRequest = 0x0001,
    kStunBindingSuccess = 0x0101,
    kStunBindingError = 0x0111,
    kStunBindingIndication = 0x0011
};

struct StunTransactionId {
    uint8_t bytes[12];

    bool operator==(const StunTransactionId &other) const;
    bool operator!=(const StunTransactionId &other) const { return !(*this == other); }
    static StunTransactionId random();
};

struct StunMessage {
    uint16_t type;
    StunTransactionId transactionId;
    bool hasUsername;
    std::string username;
    bool hasMessageIntegrity;
    size_t messageIntegrityOffset;
    bool hasFingerprint;
    bool useCandidate;
    bool controlling;
    bool controlled;
    uint64_t tieBreaker;
    int errorCode;
    bool hasMappedAddress;
    int mappedFamily;
    uint8_t mappedAddress[16];
    uint16_t mappedPort;

    StunMessage();
};

bool LooksLikeStun(const uint8_t *data, size_t size);
bool ParseStunMessage(const uint8_t *data, size_t size, StunMessage *message);
bool VerifyStunMessageIntegrity(const uint8_t *data, size_t size, const StunMessage &message, const std::string &password);

std::vector<uint8_t> BuildStunBindingRequest(
    const StunTransactionId &transactionId,
    const std::string &username,
    const std::string &password,
    uint32_t priority,
    bool controlling,
    uint64_t tieBreaker,
    bool useCandidate
);

std::vector<uint8_t> BuildStunServerBindingRequest(const StunTransactionId &transactionId);

std::vector<uint8_t> BuildStunBindingSuccess(
    const StunTransactionId &transactionId,
    uint32_t mappedAddress,
    uint16_t mappedPort,
    const std::string &password
);

std::vector<uint8_t> BuildStunBindingSuccessIPv6(
    const StunTransactionId &transactionId,
    const uint8_t *mappedAddress,
    uint16_t mappedPort,
    const std::string &password
);

std::vector<uint8_t> BuildStunRoleConflictError(
    const StunTransactionId &transactionId,
    const std::string &password
);

}
}

#endif
