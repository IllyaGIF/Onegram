#ifndef TGCALLS_GROUP_IOS6_GROUP_SCTP_H
#define TGCALLS_GROUP_IOS6_GROUP_SCTP_H

#include <deque>
#include <functional>
#include <map>
#include <stddef.h>
#include <stdint.h>
#include <string>
#include <vector>

namespace tgcalls {
namespace group {

class Ios6GroupSctp {
public:
    typedef std::function<void(const uint8_t *, size_t)> SendPacket;
    typedef std::function<void(const std::string &)> MessageReceived;
    typedef std::function<void(bool)> OpenStateChanged;

    Ios6GroupSctp(SendPacket sendPacket, MessageReceived messageReceived, OpenStateChanged openStateChanged);

    void start(int64_t nowMicros, int64_t initDelayMicros);
    void stop();
    void receivePacket(const uint8_t *data, size_t size, int64_t nowMicros);
    void tick(int64_t nowMicros);
    int64_t nextTimeoutMicros() const;

    void configureChannel(uint16_t streamId, const std::string &label);
    bool sendMessage(const std::string &message, int64_t nowMicros);
    bool sendBinary(const uint8_t *data, size_t size, int64_t nowMicros);
    bool canSend() const { return _state == StateEstablished && _openRequested; }
    bool isOpen() const { return _channelOpen; }
    size_t queuedChunks() const { return _pendingSend.size() + _outstanding.size(); }

private:
    enum State {
        StateClosed,
        StateCookieWait,
        StateCookieEchoed,
        StateEstablished
    };

    struct OutgoingChunk {
        uint32_t tsn;
        uint16_t streamId;
        uint16_t streamSequence;
        uint32_t ppid;
        uint8_t flags;
        std::vector<uint8_t> payload;
        int64_t sentMicros;
        int retransmissions;
    };

    struct IncomingChunk {
        uint16_t streamId;
        uint32_t ppid;
        uint8_t flags;
        std::vector<uint8_t> payload;
    };

    Ios6GroupSctp(const Ios6GroupSctp &) = delete;
    Ios6GroupSctp &operator=(const Ios6GroupSctp &) = delete;

    void resetAssociation();
    void sendInit(int64_t nowMicros);
    void sendCookieEcho(int64_t nowMicros);
    void sendPacket(uint32_t verificationTag, const std::vector<uint8_t> &chunks);
    void sendChunk(uint8_t type, uint8_t flags, const std::vector<uint8_t> &value);
    void sendSack();
    void sendOpenRequest(int64_t nowMicros);
    void enqueueMessage(uint16_t streamId, uint32_t ppid, const uint8_t *data, size_t size, int64_t nowMicros);
    void transmitPending(int64_t nowMicros);
    void becomeEstablished(int64_t nowMicros);
    void handleClosed(int64_t nowMicros);

    void handleInit(const uint8_t *value, size_t size, bool isAck, int64_t nowMicros);
    void handleCookieEcho(const uint8_t *value, size_t size, int64_t nowMicros);
    void handleData(uint8_t flags, const uint8_t *value, size_t size);
    void handleSack(const uint8_t *value, size_t size, int64_t nowMicros);
    void deliverReassembled(int64_t nowMicros);
    void handleUserMessage(uint16_t streamId, uint32_t ppid, const std::vector<uint8_t> &payload, int64_t nowMicros);

    SendPacket _sendPacket;
    MessageReceived _messageReceived;
    OpenStateChanged _openStateChanged;

    State _state;
    bool _started;
    bool _channelOpen;
    bool _openRequested;
    uint16_t _channelStream;
    std::string _channelLabel;
    uint32_t _localTag;
    uint32_t _peerTag;
    uint32_t _localInitialTsn;
    uint32_t _nextTsn;
    uint32_t _peerCumulativeTsn;
    bool _hasPeerCumulativeTsn;
    uint32_t _peerWindow;
    std::map<uint16_t, uint16_t> _nextStreamSequences;
    std::vector<uint8_t> _issuedCookie;
    std::vector<uint8_t> _peerCookie;

    int64_t _handshakeDeadlineMicros;
    int64_t _handshakeIntervalMicros;
    int _handshakeAttempts;
    int64_t _restartMicros;
    int64_t _rtoMicros;

    std::deque<OutgoingChunk> _outstanding;
    std::deque<OutgoingChunk> _pendingSend;
    std::map<uint32_t, IncomingChunk> _received;
    std::vector<IncomingChunk> _reassembly;
    bool _sackNeeded;
};

}
}

#endif
