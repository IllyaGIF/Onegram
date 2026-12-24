#include "group/Ios6GroupStun.h"

#include <openssl/evp.h>
#include <openssl/hmac.h>
#include <stdlib.h>
#include <string.h>

namespace tgcalls {
namespace group {

namespace {

const uint32_t kMagicCookie = 0x2112A442U;
const uint32_t kFingerprintXor = 0x5354554EU;

const uint16_t kAttributeMappedAddress = 0x0001;
const uint16_t kAttributeUsername = 0x0006;
const uint16_t kAttributeMessageIntegrity = 0x0008;
const uint16_t kAttributeErrorCode = 0x0009;
const uint16_t kAttributeXorMappedAddress = 0x0020;
const uint16_t kAttributePriority = 0x0024;
const uint16_t kAttributeUseCandidate = 0x0025;
const uint16_t kAttributeFingerprint = 0x8028;
const uint16_t kAttributeIceControlled = 0x8029;
const uint16_t kAttributeIceControlling = 0x802A;

uint16_t Read16(const uint8_t *p) {
    return (uint16_t)((p[0] << 8) | p[1]);
}

uint32_t Read32(const uint8_t *p) {
    return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | (uint32_t)p[3];
}

void Append16(std::vector<uint8_t> &out, uint16_t value) {
    out.push_back((uint8_t)(value >> 8));
    out.push_back((uint8_t)value);
}

void Append32(std::vector<uint8_t> &out, uint32_t value) {
    out.push_back((uint8_t)(value >> 24));
    out.push_back((uint8_t)(value >> 16));
    out.push_back((uint8_t)(value >> 8));
    out.push_back((uint8_t)value);
}

void Write16(std::vector<uint8_t> &out, size_t offset, uint16_t value) {
    out[offset] = (uint8_t)(value >> 8);
    out[offset + 1] = (uint8_t)value;
}

const uint32_t *Crc32Table() {
    static uint32_t table[256];
    static bool initialized = false;
    if (!initialized) {
        for (uint32_t i = 0; i < 256; ++i) {
            uint32_t value = i;
            for (int bit = 0; bit < 8; ++bit) {
                value = (value & 1) != 0 ? (0xEDB88320U ^ (value >> 1)) : (value >> 1);
            }
            table[i] = value;
        }
        initialized = true;
    }
    return table;
}

uint32_t Crc32(const uint8_t *data, size_t size) {
    const uint32_t *table = Crc32Table();
    uint32_t crc = 0xFFFFFFFFU;
    for (size_t i = 0; i < size; ++i) {
        crc = table[(crc ^ data[i]) & 0xFF] ^ (crc >> 8);
    }
    return crc ^ 0xFFFFFFFFU;
}

void HmacSha1(const std::string &key, const uint8_t *data, size_t size, uint8_t *digest) {
    unsigned int length = 20;
    HMAC(EVP_sha1(), key.data(), (int)key.size(), data, size, digest, &length);
}

std::vector<uint8_t> BeginMessage(uint16_t type, const StunTransactionId &transactionId) {
    std::vector<uint8_t> message;
    message.reserve(128);
    Append16(message, type);
    Append16(message, 0);
    Append32(message, kMagicCookie);
    message.insert(message.end(), transactionId.bytes, transactionId.bytes + 12);
    return message;
}

void AppendAttribute(std::vector<uint8_t> &message, uint16_t type, const uint8_t *value, size_t size) {
    Append16(message, type);
    Append16(message, (uint16_t)size);
    if (size != 0) {
        message.insert(message.end(), value, value + size);
    }
    while ((message.size() & 3) != 0) {
        message.push_back(0);
    }
}

void FinishMessage(std::vector<uint8_t> &message, const std::string &password) {
    if (!password.empty()) {
        Write16(message, 2, (uint16_t)(message.size() - 20 + 24));
        uint8_t digest[20];
        HmacSha1(password, &message[0], message.size(), digest);
        AppendAttribute(message, kAttributeMessageIntegrity, digest, sizeof(digest));
    }
    Write16(message, 2, (uint16_t)(message.size() - 20 + 8));
    const uint32_t crc = Crc32(&message[0], message.size()) ^ kFingerprintXor;
    uint8_t fingerprint[4] = { (uint8_t)(crc >> 24), (uint8_t)(crc >> 16), (uint8_t)(crc >> 8), (uint8_t)crc };
    AppendAttribute(message, kAttributeFingerprint, fingerprint, sizeof(fingerprint));
}

}

bool StunTransactionId::operator==(const StunTransactionId &other) const {
    return memcmp(bytes, other.bytes, sizeof(bytes)) == 0;
}

StunTransactionId StunTransactionId::random() {
    StunTransactionId result;
    for (size_t i = 0; i < sizeof(result.bytes); i += 4) {
        const uint32_t value = arc4random();
        memcpy(result.bytes + i, &value, 4);
    }
    return result;
}

StunMessage::StunMessage() :
type(0),
hasUsername(false),
hasMessageIntegrity(false),
messageIntegrityOffset(0),
hasFingerprint(false),
useCandidate(false),
controlling(false),
controlled(false),
tieBreaker(0),
errorCode(0),
hasMappedAddress(false),
mappedFamily(0),
mappedPort(0) {
    memset(transactionId.bytes, 0, sizeof(transactionId.bytes));
    memset(mappedAddress, 0, sizeof(mappedAddress));
}

bool LooksLikeStun(const uint8_t *data, size_t size) {
    return data != 0 && size >= 20 && (data[0] & 0xC0) == 0 && Read32(data + 4) == kMagicCookie && (size_t)Read16(data + 2) + 20 <= size;
}

bool ParseStunMessage(const uint8_t *data, size_t size, StunMessage *message) {
    if (!LooksLikeStun(data, size)) {
        return false;
    }
    StunMessage result;
    result.type = Read16(data);
    memcpy(result.transactionId.bytes, data + 8, 12);
    const size_t end = 20 + (size_t)Read16(data + 2);
    size_t offset = 20;
    while (offset + 4 <= end) {
        const uint16_t attributeType = Read16(data + offset);
        const size_t attributeSize = Read16(data + offset + 2);
        const size_t valueOffset = offset + 4;
        if (valueOffset + attributeSize > end) {
            return false;
        }
        const uint8_t *value = data + valueOffset;
        if (result.hasFingerprint) {
            return false;
        }
        if (result.hasMessageIntegrity && attributeType != kAttributeFingerprint) {
            offset = valueOffset + ((attributeSize + 3) & ~(size_t)3);
            continue;
        }
        switch (attributeType) {
            case kAttributeUsername:
                result.hasUsername = true;
                result.username.assign((const char *)value, attributeSize);
                break;
            case kAttributeMessageIntegrity:
                if (attributeSize != 20) {
                    return false;
                }
                result.hasMessageIntegrity = true;
                result.messageIntegrityOffset = offset;
                break;
            case kAttributeFingerprint:
                if (attributeSize != 4) {
                    return false;
                }
                if ((Crc32(data, offset) ^ kFingerprintXor) != Read32(value)) {
                    return false;
                }
                result.hasFingerprint = true;
                break;
            case kAttributeUseCandidate:
                result.useCandidate = true;
                break;
            case kAttributeIceControlling:
            case kAttributeIceControlled:
                if (attributeSize == 8) {
                    result.tieBreaker = ((uint64_t)Read32(value) << 32) | Read32(value + 4);
                }
                if (attributeType == kAttributeIceControlling) {
                    result.controlling = true;
                } else {
                    result.controlled = true;
                }
                break;
            case kAttributeMappedAddress:
            case kAttributeXorMappedAddress:
                if (attributeSize >= 8 && (value[1] == 1 || (value[1] == 2 && attributeSize >= 20)) &&
                    (!result.hasMappedAddress || attributeType == kAttributeXorMappedAddress)) {
                    const bool xored = attributeType == kAttributeXorMappedAddress;
                    const size_t length = value[1] == 1 ? 4 : 16;
                    result.hasMappedAddress = true;
                    result.mappedFamily = value[1] == 1 ? 4 : 6;
                    result.mappedPort = (uint16_t)(Read16(value + 2) ^ (xored ? (kMagicCookie >> 16) : 0));
                    for (size_t i = 0; i < length; ++i) {
                        result.mappedAddress[i] = value[4 + i] ^ (xored ? data[4 + i] : 0);
                    }
                }
                break;
            case kAttributeErrorCode:
                if (attributeSize >= 4) {
                    result.errorCode = (int)(value[2] & 0x07) * 100 + (int)value[3];
                }
                break;
            default:
                break;
        }
        offset = valueOffset + ((attributeSize + 3) & ~(size_t)3);
    }
    *message = result;
    return true;
}

bool VerifyStunMessageIntegrity(const uint8_t *data, size_t size, const StunMessage &message, const std::string &password) {
    if (!message.hasMessageIntegrity || password.empty() || message.messageIntegrityOffset + 24 > size) {
        return false;
    }
    std::vector<uint8_t> copy(data, data + message.messageIntegrityOffset);
    Write16(copy, 2, (uint16_t)(message.messageIntegrityOffset - 20 + 24));
    uint8_t digest[20];
    HmacSha1(password, &copy[0], copy.size(), digest);
    uint8_t difference = 0;
    for (size_t i = 0; i < sizeof(digest); ++i) {
        difference |= (uint8_t)(digest[i] ^ data[message.messageIntegrityOffset + 4 + i]);
    }
    return difference == 0;
}

std::vector<uint8_t> BuildStunBindingRequest(
    const StunTransactionId &transactionId,
    const std::string &username,
    const std::string &password,
    uint32_t priority,
    bool controlling,
    uint64_t tieBreaker,
    bool useCandidate
) {
    std::vector<uint8_t> message = BeginMessage(kStunBindingRequest, transactionId);
    AppendAttribute(message, kAttributeUsername, (const uint8_t *)username.data(), username.size());
    uint8_t priorityBytes[4] = { (uint8_t)(priority >> 24), (uint8_t)(priority >> 16), (uint8_t)(priority >> 8), (uint8_t)priority };
    AppendAttribute(message, kAttributePriority, priorityBytes, sizeof(priorityBytes));
    uint8_t tieBreakerBytes[8];
    for (int i = 0; i < 8; ++i) {
        tieBreakerBytes[i] = (uint8_t)(tieBreaker >> ((7 - i) * 8));
    }
    AppendAttribute(message, controlling ? kAttributeIceControlling : kAttributeIceControlled, tieBreakerBytes, sizeof(tieBreakerBytes));
    if (controlling && useCandidate) {
        AppendAttribute(message, kAttributeUseCandidate, 0, 0);
    }
    FinishMessage(message, password);
    return message;
}

std::vector<uint8_t> BuildStunServerBindingRequest(const StunTransactionId &transactionId) {
    std::vector<uint8_t> message = BeginMessage(kStunBindingRequest, transactionId);
    FinishMessage(message, std::string());
    return message;
}

std::vector<uint8_t> BuildStunBindingSuccess(
    const StunTransactionId &transactionId,
    uint32_t mappedAddress,
    uint16_t mappedPort,
    const std::string &password
) {
    std::vector<uint8_t> message = BeginMessage(kStunBindingSuccess, transactionId);
    std::vector<uint8_t> address;
    address.push_back(0);
    address.push_back(1);
    Append16(address, (uint16_t)(mappedPort ^ (kMagicCookie >> 16)));
    Append32(address, mappedAddress ^ kMagicCookie);
    AppendAttribute(message, kAttributeXorMappedAddress, &address[0], address.size());
    FinishMessage(message, password);
    return message;
}

std::vector<uint8_t> BuildStunBindingSuccessIPv6(
    const StunTransactionId &transactionId,
    const uint8_t *mappedAddress,
    uint16_t mappedPort,
    const std::string &password
) {
    std::vector<uint8_t> message = BeginMessage(kStunBindingSuccess, transactionId);
    std::vector<uint8_t> address;
    address.push_back(0);
    address.push_back(2);
    Append16(address, (uint16_t)(mappedPort ^ (kMagicCookie >> 16)));
    for (size_t i = 0; i < 16; ++i) address.push_back(mappedAddress[i] ^ message[4 + i]);
    AppendAttribute(message, kAttributeXorMappedAddress, &address[0], address.size());
    FinishMessage(message, password);
    return message;
}

std::vector<uint8_t> BuildStunRoleConflictError(
    const StunTransactionId &transactionId,
    const std::string &password
) {
    std::vector<uint8_t> message = BeginMessage(kStunBindingError, transactionId);
    static const char reason[] = "Role Conflict";
    std::vector<uint8_t> error;
    error.push_back(0);
    error.push_back(0);
    error.push_back(4);
    error.push_back(87);
    error.insert(error.end(), reason, reason + sizeof(reason) - 1);
    AppendAttribute(message, kAttributeErrorCode, &error[0], error.size());
    FinishMessage(message, password);
    return message;
}

}
}
