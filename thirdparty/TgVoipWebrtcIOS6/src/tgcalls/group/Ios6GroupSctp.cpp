#include "group/Ios6GroupSctp.h"

#include <stdlib.h>
#include <string.h>

namespace tgcalls {
namespace group {

namespace {

const uint16_t kSctpPort = 5000;
const uint32_t kAdvertisedWindow = 262144;
const uint16_t kStreamCount = 1024;
const size_t kMaxChunkPayload = 1000;
const size_t kMaxOutstanding = 64;
const uint16_t kDataChannelStream = 0;

const uint8_t kChunkData = 0;
const uint8_t kChunkInit = 1;
const uint8_t kChunkInitAck = 2;
const uint8_t kChunkSack = 3;
const uint8_t kChunkHeartbeat = 4;
const uint8_t kChunkHeartbeatAck = 5;
const uint8_t kChunkAbort = 6;
const uint8_t kChunkShutdown = 7;
const uint8_t kChunkShutdownAck = 8;
const uint8_t kChunkCookieEcho = 10;
const uint8_t kChunkCookieAck = 11;
const uint8_t kChunkShutdownComplete = 14;

const uint8_t kChunkForwardTsn = 192;
const uint16_t kParameterForwardTsnSupported = 0xC000;
const uint16_t kParameterStateCookie = 0x0007;

const uint32_t kPpidControl = 50;
const uint32_t kPpidString = 51;
const uint32_t kPpidBinary = 53;
const uint32_t kPpidStringEmpty = 56;
const uint32_t kPpidBinaryEmpty = 57;

const uint8_t kDataChannelOpen = 0x03;
const uint8_t kDataChannelAck = 0x02;

const uint8_t kDataFlagEnd = 0x01;
const uint8_t kDataFlagBegin = 0x02;
const uint8_t kDataFlagUnordered = 0x04;

const int64_t kInitialRtoMicros = 1000000;
const int64_t kMaxRtoMicros = 8000000;
const int kMaxHandshakeAttempts = 12;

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

bool TsnNewer(uint32_t value, uint32_t reference) {
    return value != reference && (uint32_t)(value - reference) < 0x80000000U;
}

const uint32_t *Crc32cTable() {
    static uint32_t table[256];
    static bool initialized = false;
    if (!initialized) {
        for (uint32_t i = 0; i < 256; ++i) {
            uint32_t value = i;
            for (int bit = 0; bit < 8; ++bit) {
                value = (value & 1) != 0 ? (0x82F63B78U ^ (value >> 1)) : (value >> 1);
            }
            table[i] = value;
        }
        initialized = true;
    }
    return table;
}

uint32_t Crc32c(const uint8_t *data, size_t size) {
    const uint32_t *table = Crc32cTable();
    uint32_t crc = 0xFFFFFFFFU;
    for (size_t i = 0; i < size; ++i) {
        crc = table[(crc ^ data[i]) & 0xFF] ^ (crc >> 8);
    }
    return crc ^ 0xFFFFFFFFU;
}

uint32_t NonZeroRandom() {
    uint32_t value = 0;
    while (value == 0) {
        value = arc4random();
    }
    return value;
}

}

Ios6GroupSctp::Ios6GroupSctp(SendPacket sendPacket, MessageReceived messageReceived, OpenStateChanged openStateChanged) :
_sendPacket(sendPacket),
_messageReceived(messageReceived),
_openStateChanged(openStateChanged),
_state(StateClosed),
_started(false),
_channelOpen(false),
_openRequested(false),
_channelStream(kDataChannelStream),
_channelLabel("data"),
_localTag(0),
_peerTag(0),
_localInitialTsn(0),
_nextTsn(0),
_peerCumulativeTsn(0),
_hasPeerCumulativeTsn(false),
_peerWindow(kAdvertisedWindow),
_handshakeDeadlineMicros(0),
_handshakeIntervalMicros(kInitialRtoMicros),
_handshakeAttempts(0),
_restartMicros(0),
_rtoMicros(kInitialRtoMicros),
_sackNeeded(false) {
}

void Ios6GroupSctp::resetAssociation() {
    _state = StateClosed;
    _localTag = NonZeroRandom();
    _peerTag = 0;
    _localInitialTsn = arc4random();
    _nextTsn = _localInitialTsn;
    _peerCumulativeTsn = 0;
    _hasPeerCumulativeTsn = false;
    _peerWindow = kAdvertisedWindow;
    _nextStreamSequences.clear();
    _issuedCookie.clear();
    _peerCookie.clear();
    _handshakeDeadlineMicros = 0;
    _handshakeIntervalMicros = kInitialRtoMicros;
    _handshakeAttempts = 0;
    _rtoMicros = kInitialRtoMicros;
    _outstanding.clear();
    _pendingSend.clear();
    _received.clear();
    _reassembly.clear();
    _sackNeeded = false;
    _openRequested = false;
    if (_channelOpen) {
        _channelOpen = false;
        if (_openStateChanged) {
            _openStateChanged(false);
        }
    }
}

void Ios6GroupSctp::start(int64_t nowMicros, int64_t initDelayMicros) {
    _started = true;
    _restartMicros = 0;
    resetAssociation();
    if (initDelayMicros > 0) {
        _restartMicros = nowMicros + initDelayMicros;
    } else {
        sendInit(nowMicros);
    }
}

void Ios6GroupSctp::stop() {
    if (_state == StateEstablished && _peerTag != 0) {
        std::vector<uint8_t> chunk;
        chunk.push_back(kChunkAbort);
        chunk.push_back(0);
        Append16(chunk, 4);
        sendPacket(_peerTag, chunk);
    }
    _started = false;
    _pendingSend.clear();
    resetAssociation();
}

void Ios6GroupSctp::sendPacket(uint32_t verificationTag, const std::vector<uint8_t> &chunks) {
    std::vector<uint8_t> packet;
    packet.reserve(12 + chunks.size());
    Append16(packet, kSctpPort);
    Append16(packet, kSctpPort);
    Append32(packet, verificationTag);
    Append32(packet, 0);
    packet.insert(packet.end(), chunks.begin(), chunks.end());
    const uint32_t crc = Crc32c(&packet[0], packet.size());
    packet[8] = (uint8_t)crc;
    packet[9] = (uint8_t)(crc >> 8);
    packet[10] = (uint8_t)(crc >> 16);
    packet[11] = (uint8_t)(crc >> 24);
    if (_sendPacket) {
        _sendPacket(&packet[0], packet.size());
    }
}

void Ios6GroupSctp::sendChunk(uint8_t type, uint8_t flags, const std::vector<uint8_t> &value) {
    std::vector<uint8_t> chunk;
    chunk.push_back(type);
    chunk.push_back(flags);
    Append16(chunk, (uint16_t)(4 + value.size()));
    chunk.insert(chunk.end(), value.begin(), value.end());
    while ((chunk.size() & 3) != 0) {
        chunk.push_back(0);
    }
    sendPacket(type == kChunkInit ? 0 : _peerTag, chunk);
}

void Ios6GroupSctp::sendInit(int64_t nowMicros) {
    std::vector<uint8_t> value;
    Append32(value, _localTag);
    Append32(value, kAdvertisedWindow);
    Append16(value, kStreamCount);
    Append16(value, kStreamCount);
    Append32(value, _localInitialTsn);
    Append16(value, kParameterForwardTsnSupported);
    Append16(value, 4);
    _state = StateCookieWait;
    sendChunk(kChunkInit, 0, value);
    ++_handshakeAttempts;
    _handshakeDeadlineMicros = nowMicros + _handshakeIntervalMicros;
}

void Ios6GroupSctp::sendCookieEcho(int64_t nowMicros) {
    _state = StateCookieEchoed;
    sendChunk(kChunkCookieEcho, 0, _peerCookie);
    ++_handshakeAttempts;
    _handshakeDeadlineMicros = nowMicros + _handshakeIntervalMicros;
}

void Ios6GroupSctp::receivePacket(const uint8_t *data, size_t size, int64_t nowMicros) {
    if (!_started || data == 0 || size < 12) {
        return;
    }
    std::vector<uint8_t> copy(data, data + size);
    const uint32_t checksum = (uint32_t)copy[8] | ((uint32_t)copy[9] << 8) | ((uint32_t)copy[10] << 16) | ((uint32_t)copy[11] << 24);
    copy[8] = 0;
    copy[9] = 0;
    copy[10] = 0;
    copy[11] = 0;
    if (Crc32c(&copy[0], copy.size()) != checksum) {
        return;
    }
    const uint32_t verificationTag = Read32(data + 4);
    size_t offset = 12;
    while (offset + 4 <= size) {
        const uint8_t type = data[offset];
        const uint8_t flags = data[offset + 1];
        const size_t length = Read16(data + offset + 2);
        if (length < 4 || offset + length > size) {
            return;
        }
        const uint8_t *value = data + offset + 4;
        const size_t valueSize = length - 4;
        const bool tagValid = verificationTag == _localTag;
        switch (type) {
            case kChunkInit:
                if (verificationTag == 0) {
                    handleInit(value, valueSize, false, nowMicros);
                }
                return;
            case kChunkInitAck:
                if (tagValid) {
                    handleInit(value, valueSize, true, nowMicros);
                }
                break;
            case kChunkCookieEcho:
                if (tagValid) {
                    handleCookieEcho(value, valueSize, nowMicros);
                }
                break;
            case kChunkCookieAck:
                if (tagValid && _state == StateCookieEchoed) {
                    becomeEstablished(nowMicros);
                }
                break;
            case kChunkData:
                if (tagValid && _state == StateEstablished) {
                    handleData(flags, value, valueSize);
                }
                break;
            case kChunkForwardTsn:
                if (tagValid && _state == StateEstablished && valueSize >= 4 && valueSize % 4 == 0) {
                    const uint32_t through = Read32(value);
                    deliverReassembled(nowMicros);
                    while (TsnNewer(through, _peerCumulativeTsn)) {
                        uint32_t distance = through - _peerCumulativeTsn;
                        if (!_received.empty()) {
                            std::map<uint32_t, IncomingChunk>::const_iterator next = _received.upper_bound(_peerCumulativeTsn);
                            if (next == _received.end()) next = _received.begin();
                            const uint32_t offset = next->first - _peerCumulativeTsn;
                            if (offset && offset <= distance) distance = offset - 1;
                        }
                        _reassembly.clear();
                        _peerCumulativeTsn += distance;
                        deliverReassembled(nowMicros);
                    }
                    _sackNeeded = true;
                }
                break;
            case kChunkSack:
                if (tagValid && _state == StateEstablished) {
                    handleSack(value, valueSize, nowMicros);
                }
                break;
            case kChunkHeartbeat:
                if (tagValid) {
                    sendChunk(kChunkHeartbeatAck, 0, std::vector<uint8_t>(value, value + valueSize));
                }
                break;
            case kChunkAbort:
                if (tagValid || ((flags & 1) != 0 && verificationTag == _peerTag)) {
                    handleClosed(nowMicros);
                }
                return;
            case kChunkShutdown:
                if (tagValid) {
                    sendChunk(kChunkShutdownAck, 0, std::vector<uint8_t>());
                    handleClosed(nowMicros);
                }
                return;
            case kChunkShutdownAck:
                if (tagValid) {
                    std::vector<uint8_t> chunk;
                    chunk.push_back(kChunkShutdownComplete);
                    chunk.push_back(0);
                    Append16(chunk, 4);
                    sendPacket(_peerTag, chunk);
                    handleClosed(nowMicros);
                }
                return;
            default:
                if ((type & 0x80) == 0) {
                    return;
                }
                break;
        }
        offset += (length + 3) & ~(size_t)3;
    }
    deliverReassembled(nowMicros);
    if (_sackNeeded) {
        _sackNeeded = false;
        sendSack();
    }
}

void Ios6GroupSctp::handleInit(const uint8_t *value, size_t size, bool isAck, int64_t nowMicros) {
    if (size < 16) {
        return;
    }
    const uint32_t initiateTag = Read32(value);
    const uint32_t peerWindow = Read32(value + 4);
    const uint32_t peerInitialTsn = Read32(value + 12);
    if (initiateTag == 0) {
        return;
    }
    if (isAck) {
        if (_state != StateCookieWait) {
            return;
        }
        std::vector<uint8_t> cookie;
        size_t offset = 16;
        while (offset + 4 <= size) {
            const uint16_t parameterType = Read16(value + offset);
            const size_t parameterLength = Read16(value + offset + 2);
            if (parameterLength < 4 || offset + parameterLength > size) {
                break;
            }
            if (parameterType == kParameterStateCookie) {
                cookie.assign(value + offset + 4, value + offset + parameterLength);
            }
            offset += (parameterLength + 3) & ~(size_t)3;
        }
        if (cookie.empty()) {
            return;
        }
        _peerTag = initiateTag;
        _peerWindow = peerWindow;
        _peerCumulativeTsn = peerInitialTsn - 1;
        _hasPeerCumulativeTsn = true;
        _peerCookie = cookie;
        _handshakeAttempts = 0;
        _handshakeIntervalMicros = kInitialRtoMicros;
        sendCookieEcho(nowMicros);
        return;
    }
    if (_state == StateEstablished && initiateTag != _peerTag) {
        resetAssociation();
    }
    _restartMicros = 0;
    std::vector<uint8_t> cookie;
    Append32(cookie, _localTag);
    Append32(cookie, initiateTag);
    Append32(cookie, peerInitialTsn);
    Append32(cookie, peerWindow);
    for (int i = 0; i < 4; ++i) {
        Append32(cookie, arc4random());
    }
    _issuedCookie = cookie;
    std::vector<uint8_t> ack;
    Append32(ack, _localTag);
    Append32(ack, kAdvertisedWindow);
    Append16(ack, kStreamCount);
    Append16(ack, kStreamCount);
    Append32(ack, _localInitialTsn);
    Append16(ack, kParameterForwardTsnSupported);
    Append16(ack, 4);
    Append16(ack, kParameterStateCookie);
    Append16(ack, (uint16_t)(4 + cookie.size()));
    ack.insert(ack.end(), cookie.begin(), cookie.end());
    std::vector<uint8_t> chunk;
    chunk.push_back(kChunkInitAck);
    chunk.push_back(0);
    Append16(chunk, (uint16_t)(4 + ack.size()));
    chunk.insert(chunk.end(), ack.begin(), ack.end());
    sendPacket(initiateTag, chunk);
}

void Ios6GroupSctp::handleCookieEcho(const uint8_t *value, size_t size, int64_t nowMicros) {
    if (_issuedCookie.empty() || size != _issuedCookie.size() || memcmp(value, &_issuedCookie[0], size) != 0) {
        if (_state == StateEstablished) {
            sendChunk(kChunkCookieAck, 0, std::vector<uint8_t>());
        }
        return;
    }
    const uint32_t peerTag = Read32(value + 4);
    const uint32_t peerInitialTsn = Read32(value + 8);
    const uint32_t peerWindow = Read32(value + 12);
    const bool restart = _state == StateEstablished && peerTag != _peerTag;
    if (restart) {
        resetAssociation();
        _issuedCookie.assign(value, value + size);
    }
    if (_state != StateEstablished) {
        _peerTag = peerTag;
        _peerWindow = peerWindow;
        _peerCumulativeTsn = peerInitialTsn - 1;
        _hasPeerCumulativeTsn = true;
    }
    sendChunk(kChunkCookieAck, 0, std::vector<uint8_t>());
    if (_state != StateEstablished) {
        becomeEstablished(nowMicros);
    }
}

void Ios6GroupSctp::becomeEstablished(int64_t nowMicros) {
    _state = StateEstablished;
    _handshakeDeadlineMicros = 0;
    _handshakeAttempts = 0;
    if (!_openRequested) {
        sendOpenRequest(nowMicros);
    }
    transmitPending(nowMicros);
}

void Ios6GroupSctp::handleClosed(int64_t nowMicros) {
    const bool wasStarted = _started;
    resetAssociation();
    if (wasStarted) {
        _restartMicros = nowMicros + kInitialRtoMicros;
    }
}

void Ios6GroupSctp::configureChannel(uint16_t streamId, const std::string &label) {
    _channelStream = streamId;
    _channelLabel = label.size() > 0xFFFF ? label.substr(0, 0xFFFF) : label;
}

void Ios6GroupSctp::sendOpenRequest(int64_t nowMicros) {
    std::vector<uint8_t> message;
    message.push_back(kDataChannelOpen);
    message.push_back(0x00);
    Append16(message, 0);
    Append32(message, 0);
    Append16(message, (uint16_t)_channelLabel.size());
    Append16(message, 0);
    message.insert(message.end(), _channelLabel.begin(), _channelLabel.end());
    _openRequested = true;
    enqueueMessage(_channelStream, kPpidControl, &message[0], message.size(), nowMicros);
}

void Ios6GroupSctp::enqueueMessage(uint16_t streamId, uint32_t ppid, const uint8_t *data, size_t size, int64_t nowMicros) {
    const uint16_t streamSequence = _nextStreamSequences[streamId]++;
    size_t offset = 0;
    do {
        const size_t amount = size - offset > kMaxChunkPayload ? kMaxChunkPayload : size - offset;
        OutgoingChunk chunk;
        chunk.tsn = 0;
        chunk.streamId = streamId;
        chunk.streamSequence = streamSequence;
        chunk.ppid = ppid;
        chunk.flags = 0;
        if (offset == 0) {
            chunk.flags |= kDataFlagBegin;
        }
        if (offset + amount == size) {
            chunk.flags |= kDataFlagEnd;
        }
        if (amount != 0) {
            chunk.payload.assign(data + offset, data + offset + amount);
        }
        chunk.sentMicros = 0;
        chunk.retransmissions = 0;
        _pendingSend.push_back(chunk);
        offset += amount;
    } while (offset < size);
    transmitPending(nowMicros);
}

void Ios6GroupSctp::transmitPending(int64_t nowMicros) {
    if (_state != StateEstablished) {
        return;
    }
    while (!_pendingSend.empty() && _outstanding.size() < kMaxOutstanding) {
        OutgoingChunk chunk = _pendingSend.front();
        _pendingSend.pop_front();
        chunk.tsn = _nextTsn++;
        chunk.sentMicros = nowMicros;
        std::vector<uint8_t> value;
        Append32(value, chunk.tsn);
        Append16(value, chunk.streamId);
        Append16(value, chunk.streamSequence);
        Append32(value, chunk.ppid);
        value.insert(value.end(), chunk.payload.begin(), chunk.payload.end());
        sendChunk(kChunkData, chunk.flags, value);
        _outstanding.push_back(chunk);
    }
}

void Ios6GroupSctp::handleData(uint8_t flags, const uint8_t *value, size_t size) {
    if (size < 12 || !_hasPeerCumulativeTsn) {
        return;
    }
    const uint32_t tsn = Read32(value);
    _sackNeeded = true;
    if (!TsnNewer(tsn, _peerCumulativeTsn) || _received.find(tsn) != _received.end()) {
        return;
    }
    IncomingChunk chunk;
    chunk.streamId = Read16(value + 4);
    chunk.ppid = Read32(value + 8);
    chunk.flags = flags;
    chunk.payload.assign(value + 12, value + size);
    _received.insert(std::make_pair(tsn, chunk));
}

void Ios6GroupSctp::deliverReassembled(int64_t nowMicros) {
    if (_state != StateEstablished) {
        return;
    }
    for (;;) {
        std::map<uint32_t, IncomingChunk>::iterator it = _received.find(_peerCumulativeTsn + 1);
        if (it == _received.end()) {
            break;
        }
        IncomingChunk chunk = it->second;
        _received.erase(it);
        ++_peerCumulativeTsn;
        if ((chunk.flags & kDataFlagBegin) != 0) {
            _reassembly.clear();
        } else if (_reassembly.empty()) {
            continue;
        }
        _reassembly.push_back(chunk);
        if ((chunk.flags & kDataFlagEnd) != 0) {
            std::vector<uint8_t> payload;
            for (size_t i = 0; i < _reassembly.size(); ++i) {
                payload.insert(payload.end(), _reassembly[i].payload.begin(), _reassembly[i].payload.end());
            }
            const uint16_t streamId = _reassembly[0].streamId;
            const uint32_t ppid = _reassembly[0].ppid;
            _reassembly.clear();
            handleUserMessage(streamId, ppid, payload, nowMicros);
            if (_state != StateEstablished) {
                return;
            }
        }
    }
}

void Ios6GroupSctp::handleUserMessage(uint16_t streamId, uint32_t ppid, const std::vector<uint8_t> &payload, int64_t nowMicros) {
    if (ppid == kPpidControl) {
        if (payload.empty()) {
            return;
        }
        if (payload[0] == kDataChannelAck) {
            if (!_channelOpen) {
                _channelOpen = true;
                if (_openStateChanged) {
                    _openStateChanged(true);
                }
            }
        } else if (payload[0] == kDataChannelOpen) {
            const uint8_t ack = kDataChannelAck;
            enqueueMessage(streamId, kPpidControl, &ack, 1, nowMicros);
            if (!_channelOpen && streamId == _channelStream) {
                _channelOpen = true;
                if (_openStateChanged) {
                    _openStateChanged(true);
                }
            }
        }
        return;
    }
    if (ppid == kPpidString || ppid == kPpidBinary) {
        if (!_channelOpen) {
            _channelOpen = true;
            if (_openStateChanged) {
                _openStateChanged(true);
            }
        }
        if (_messageReceived) {
            _messageReceived(std::string(payload.begin(), payload.end()));
        }
    } else if (ppid == kPpidStringEmpty || ppid == kPpidBinaryEmpty) {
        if (_messageReceived) {
            _messageReceived(std::string());
        }
    }
}

void Ios6GroupSctp::sendSack() {
    if (!_hasPeerCumulativeTsn) {
        return;
    }
    std::vector<uint8_t> value;
    Append32(value, _peerCumulativeTsn);
    Append32(value, kAdvertisedWindow);
    std::vector<std::pair<uint16_t, uint16_t> > gaps;
    for (std::map<uint32_t, IncomingChunk>::iterator it = _received.begin(); it != _received.end(); ++it) {
        const uint32_t offset = it->first - _peerCumulativeTsn;
        if (offset == 0 || offset > 0xFFFF) {
            continue;
        }
        const uint32_t lastOffset = gaps.empty() ? 0 : gaps.back().second;
        if (!gaps.empty() && lastOffset + 1 == offset) {
            gaps.back().second = (uint16_t)offset;
        } else if (gaps.size() < 16) {
            gaps.push_back(std::make_pair((uint16_t)offset, (uint16_t)offset));
        }
    }
    Append16(value, (uint16_t)gaps.size());
    Append16(value, 0);
    for (size_t i = 0; i < gaps.size(); ++i) {
        Append16(value, gaps[i].first);
        Append16(value, gaps[i].second);
    }
    sendChunk(kChunkSack, 0, value);
}

void Ios6GroupSctp::handleSack(const uint8_t *value, size_t size, int64_t nowMicros) {
    if (size < 12) {
        return;
    }
    const uint32_t cumulativeTsn = Read32(value);
    _peerWindow = Read32(value + 4);
    bool progressed = false;
    while (!_outstanding.empty() && !TsnNewer(_outstanding.front().tsn, cumulativeTsn)) {
        if (_outstanding.front().retransmissions == 0) {
            const int64_t sample = nowMicros - _outstanding.front().sentMicros;
            if (sample > 0) {
                int64_t rto = sample * 3;
                if (rto < 200000) {
                    rto = 200000;
                }
                if (rto > kMaxRtoMicros) {
                    rto = kMaxRtoMicros;
                }
                _rtoMicros = (_rtoMicros * 3 + rto) / 4;
            }
        }
        _outstanding.pop_front();
        progressed = true;
    }
    if (progressed) {
        transmitPending(nowMicros);
    }
}

void Ios6GroupSctp::tick(int64_t nowMicros) {
    if (!_started) {
        return;
    }
    if (_state == StateClosed) {
        if (_restartMicros != 0 && nowMicros >= _restartMicros) {
            _restartMicros = 0;
            resetAssociation();
            sendInit(nowMicros);
        }
        return;
    }
    if (_state == StateCookieWait || _state == StateCookieEchoed) {
        if (_handshakeDeadlineMicros != 0 && nowMicros >= _handshakeDeadlineMicros) {
            if (_handshakeAttempts >= kMaxHandshakeAttempts) {
                handleClosed(nowMicros);
                return;
            }
            _handshakeIntervalMicros = _handshakeIntervalMicros * 2 > kMaxRtoMicros ? kMaxRtoMicros : _handshakeIntervalMicros * 2;
            if (_state == StateCookieWait) {
                sendInit(nowMicros);
            } else {
                sendCookieEcho(nowMicros);
            }
        }
        return;
    }
    if (!_outstanding.empty() && nowMicros - _outstanding.front().sentMicros >= _rtoMicros) {
        for (size_t i = 0; i < _outstanding.size(); ++i) {
            OutgoingChunk &chunk = _outstanding[i];
            if (nowMicros - chunk.sentMicros < _rtoMicros) {
                continue;
            }
            chunk.sentMicros = nowMicros;
            ++chunk.retransmissions;
            std::vector<uint8_t> value;
            Append32(value, chunk.tsn);
            Append16(value, chunk.streamId);
            Append16(value, chunk.streamSequence);
            Append32(value, chunk.ppid);
            value.insert(value.end(), chunk.payload.begin(), chunk.payload.end());
            sendChunk(kChunkData, chunk.flags, value);
        }
        _rtoMicros = _rtoMicros * 2 > kMaxRtoMicros ? kMaxRtoMicros : _rtoMicros * 2;
    }
}

int64_t Ios6GroupSctp::nextTimeoutMicros() const {
    if (!_started) {
        return 0;
    }
    if (_state == StateClosed) {
        return _restartMicros;
    }
    if (_state != StateEstablished) {
        return _handshakeDeadlineMicros;
    }
    if (!_outstanding.empty()) {
        return _outstanding.front().sentMicros + _rtoMicros;
    }
    return 0;
}

bool Ios6GroupSctp::sendMessage(const std::string &message, int64_t nowMicros) {
    if (!_started || !canSend()) {
        return false;
    }
    if (message.empty()) {
        const uint8_t zero = 0;
        enqueueMessage(_channelStream, kPpidStringEmpty, &zero, 1, nowMicros);
    } else {
        enqueueMessage(_channelStream, kPpidString, (const uint8_t *)message.data(), message.size(), nowMicros);
    }
    return true;
}

bool Ios6GroupSctp::sendBinary(const uint8_t *data, size_t size, int64_t nowMicros) {
    if (!_started || !canSend()) {
        return false;
    }
    if (size == 0) {
        const uint8_t zero = 0;
        enqueueMessage(_channelStream, kPpidBinaryEmpty, &zero, 1, nowMicros);
    } else {
        enqueueMessage(_channelStream, kPpidBinary, data, size, nowMicros);
    }
    return true;
}

}
}
