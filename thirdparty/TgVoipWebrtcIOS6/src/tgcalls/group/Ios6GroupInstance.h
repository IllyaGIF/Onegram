#ifndef TGCALLS_GROUP_IOS6_GROUP_INSTANCE_H
#define TGCALLS_GROUP_IOS6_GROUP_INSTANCE_H

#include "../Proxy.h"
#include "GroupJoinPayload.h"
#include "Ios6GroupTypes.h"

#include <functional>
#include <memory>
#include <stdint.h>
#include <string>
#include <vector>

namespace tgcalls {

class VideoFrameSink;

namespace group {

enum GroupConnectionMode {
    GroupConnectionModeNone = 0,
    GroupConnectionModeRtc = 1,
    GroupConnectionModeBroadcast = 2
};

enum GroupVideoQuality {
    GroupVideoQualityNone = 0,
    GroupVideoQualityThumbnail = 1,
    GroupVideoQualityMedium = 2,
    GroupVideoQualityFull = 3
};

struct GroupVideoChannelRequest {
    std::string endpointId;
    std::vector<GroupJoinPayloadVideoSourceGroup> ssrcGroups;
    GroupVideoQuality minQuality;
    GroupVideoQuality maxQuality;

    GroupVideoChannelRequest() : minQuality(GroupVideoQualityNone), maxQuality(GroupVideoQualityNone) {}
};

struct GroupInstanceConfiguration {
    GroupAudioConfiguration audio;
    bool allowAeadAes128Gcm;
    std::shared_ptr<Proxy> proxy;

    GroupInstanceConfiguration() : allowAeadAes128Gcm(true) {}
};

struct GroupInstanceCallbacks {
    std::function<void(bool isConnected, bool isTransitioningFromBroadcastToRtc)> networkStateUpdated;
    std::function<void(const std::vector<GroupAudioLevel> &levels)> audioLevelsUpdated;
    std::function<void(int64_t timestampMilliseconds, int64_t durationMilliseconds)> requestBroadcastPart;
    std::function<void()> requestCurrentTime;
    std::function<void()> rejoinNeeded;
};

class Ios6GroupInstanceInternal;

class Ios6GroupInstance {
public:
    Ios6GroupInstance(const GroupInstanceConfiguration &configuration, const GroupInstanceCallbacks &callbacks);
    ~Ios6GroupInstance();

    void emitJoinPayload(std::function<void(uint32_t ssrc, const std::string &payload)> completion);
    void setJoinResponsePayload(const std::string &payload);
    void setConnectionMode(GroupConnectionMode mode, bool keepBroadcastIfWasEnabled);
    void setIsMuted(bool isMuted);
    void setVolume(uint32_t ssrc, double volume);
    void setRequestedVideoChannels(const std::vector<GroupVideoChannelRequest> &channels);
    void setVideoSink(const std::string &endpointId, const std::shared_ptr<VideoFrameSink> &sink);
    void handleBroadcastCurrentTime(int64_t timestampMilliseconds);
    void handleBroadcastPart(const GroupBroadcastPart &part);
    void stop();

private:
    Ios6GroupInstance(const Ios6GroupInstance &) = delete;
    Ios6GroupInstance &operator=(const Ios6GroupInstance &) = delete;

    std::shared_ptr<Ios6GroupInstanceInternal> _internal;
};

}
}

#endif
