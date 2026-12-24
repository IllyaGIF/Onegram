#ifndef TGCALLS_GROUP_IOS6_GROUP_BROADCAST_H
#define TGCALLS_GROUP_IOS6_GROUP_BROADCAST_H

#include "group/Ios6GroupAudio.h"

#include <functional>
#include <map>
#include <memory>
#include <stdint.h>
#include <string>
#include <vector>

struct OpusMSDecoder;

namespace tgcalls {
namespace group {

class Ios6GroupBroadcast {
public:
    typedef std::function<void(int64_t timestampMilliseconds, int64_t durationMilliseconds)> RequestPart;
    typedef std::function<void()> RequestCurrentTime;
    typedef std::function<void()> RejoinNeeded;

    Ios6GroupBroadcast(const std::shared_ptr<Ios6GroupAudio> &audio, RequestPart requestPart, RequestCurrentTime requestCurrentTime, RejoinNeeded rejoinNeeded);
    ~Ios6GroupBroadcast();

    void start(int64_t nowMicros);
    void stop();
    bool isActive() const { return _state != StateIdle; }

    void handleCurrentTime(int64_t timestampMilliseconds, int64_t nowMicros);
    void handlePart(const GroupBroadcastPart &part, int64_t nowMicros);
    void tick(int64_t nowMicros);
    int64_t nextTimeoutMicros() const;

private:
    enum State {
        StateIdle,
        StateWaitingForTime,
        StateRunning
    };

    struct ChannelUpdate {
        int frameIndex;
        int channel;
        uint32_t ssrc;
    };

    struct DecodedPart {
        std::vector<std::vector<GroupBroadcastChannelFrame> > frames;
    };

    struct PendingRequest {
        int64_t timestampMilliseconds;
        int64_t retryMicros;
        int attempts;
        bool inFlight;
    };

    Ios6GroupBroadcast(const Ios6GroupBroadcast &) = delete;
    Ios6GroupBroadcast &operator=(const Ios6GroupBroadcast &) = delete;

    void requestTime(int64_t nowMicros);
    void schedule(int64_t nowMicros);
    void flush();
    bool decodePart(const std::vector<uint8_t> &data, DecodedPart *result);
    void resetDecoder();

    std::shared_ptr<Ios6GroupAudio> _audio;
    RequestPart _requestPart;
    RequestCurrentTime _requestCurrentTime;
    RejoinNeeded _rejoinNeeded;

    State _state;
    int64_t _segmentDurationMilliseconds;
    int64_t _nextRequestTimestamp;
    int64_t _nextPlayTimestamp;
    int64_t _timeRetryMicros;
    std::map<int64_t, PendingRequest> _pending;
    std::map<int64_t, DecodedPart> _decoded;

    OpusMSDecoder *_decoder;
    int _decoderChannels;
    int _decoderStreams;
    int _decoderCoupled;
    std::vector<uint8_t> _decoderMapping;
};

}
}

#endif
