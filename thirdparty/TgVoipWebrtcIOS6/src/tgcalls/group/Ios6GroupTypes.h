#ifndef TGCALLS_GROUP_IOS6_GROUP_TYPES_H
#define TGCALLS_GROUP_IOS6_GROUP_TYPES_H

#include <stddef.h>
#include <stdint.h>
#include <vector>

namespace tgcalls {
namespace group {

struct GroupAudioLevel {
    uint32_t ssrc;
    float level;
    bool voice;
};

struct GroupAudioConfiguration {
    int frameDurationMs;
    int encoderComplexity;
    int encoderBitrate;
    size_t maxDecodedSources;

    GroupAudioConfiguration() : frameDurationMs(20), encoderComplexity(5), encoderBitrate(32000), maxDecodedSources(16) {}
};

struct GroupBroadcastPart {
    enum Status {
        StatusSuccess,
        StatusNotReady,
        StatusResyncNeeded,
        StatusRejoinNeeded
    };

    Status status;
    int64_t timestampMilliseconds;
    double responseTimestamp;
    std::vector<uint8_t> data;

    GroupBroadcastPart() : status(StatusNotReady), timestampMilliseconds(0), responseTimestamp(0.0) {}
};

}
}

#endif
