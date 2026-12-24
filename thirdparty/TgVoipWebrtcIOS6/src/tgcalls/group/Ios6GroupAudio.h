#ifndef TGCALLS_GROUP_IOS6_GROUP_AUDIO_H
#define TGCALLS_GROUP_IOS6_GROUP_AUDIO_H

#include "group/Ios6GroupTypes.h"
#include "rtp/MediaPacket.h"
#include "rtp/RtpPacket.h"
#include "rtp/RtpStatistics.h"

#include <deque>
#include <map>
#include <memory>
#include <pthread.h>
#include <stdint.h>
#include <vector>

extern "C" {
#include "opus.h"
}

namespace tgvoip {
namespace audio {
class AudioUnitIO;
class AudioInput;
class AudioOutput;
}
}

namespace tgcalls {
namespace group {

struct GroupBroadcastChannelFrame {
    uint32_t ssrc;
    std::vector<int16_t> samples;
};

class Ios6GroupAudio {
public:
    enum {
        kSampleRate = 48000,
        kFrameSamples = 960,
        kBroadcastFrameSamples = 480
    };

    struct Statistics {
        uint32_t inputFrames;
        uint32_t sentPackets;
        uint32_t receivedPackets;
        uint32_t sources;
        uint32_t decodingSources;
        uint32_t mixedFrames;
        uint32_t audibleFrames;
        uint32_t outputFrames;
        uint32_t outputUnderruns;
        bool audioUnitFailed;
    };

    Ios6GroupAudio(const GroupAudioConfiguration &configuration, const std::shared_ptr<rtp::MediaPacketSink> &sink);
    ~Ios6GroupAudio();

    void start(bool enableInput);
    void setInputEnabled(bool enabled);
    void setOutgoing(uint32_t ssrc, const rtp::RtpExtensionMap &extensions);
    void setSendingEnabled(bool enabled);
    void setMuted(bool muted);
    void setVolume(uint32_t ssrc, float volume);

    void handleIncomingRtp(const rtp::RtpPacketView &packet, const rtp::RtpExtensionMap &extensions, int64_t arrivalMicros);
    void resetIncoming();

    void pushBroadcastFrame(const std::vector<GroupBroadcastChannelFrame> &channels);
    void resetBroadcast();
    int broadcastBufferedMilliseconds();

    bool makeSenderInfo(int64_t nowMicros, uint64_t ntpNow, rtp::RtcpSenderInfo *info);
    size_t makeReportBlocks(int64_t nowMicros, rtp::RtcpReportBlock *blocks, size_t capacity);
    void onSenderReport(uint32_t ssrc, const rtp::RtcpSenderInfo &info, int64_t arrivalMicros);
    void collectLevels(std::vector<GroupAudioLevel> &levels, int64_t nowMicros);
    Statistics statistics();

private:
    class Source;
    struct BroadcastFrame;

    Ios6GroupAudio(const Ios6GroupAudio &) = delete;
    Ios6GroupAudio &operator=(const Ios6GroupAudio &) = delete;

    static size_t inputCallback(unsigned char *data, size_t length, void *context);
    static size_t outputCallback(unsigned char *data, size_t length, void *context);
    static void *mixerEntry(void *context);

    void handleInput(const int16_t *samples, size_t count);
    void encodeAndSend(const int16_t *samples, size_t count, int64_t nowMicros);
    void fillOutput(int16_t *samples, size_t count);
    void mixerLoop();
    bool mixFrame(int16_t *output);
    void updateDecodedSelection(int64_t nowMicros);

    GroupAudioConfiguration _configuration;
    std::shared_ptr<rtp::MediaPacketSink> _sink;

    bool _started;
    bool _inputEnabled;
    bool _audioUnitFailed;
    std::unique_ptr<tgvoip::audio::AudioUnitIO> _audioUnit;
    std::unique_ptr<tgvoip::audio::AudioInput> _audioInput;
    std::unique_ptr<tgvoip::audio::AudioOutput> _audioOutput;

    pthread_mutex_t _outgoingMutex;
    OpusEncoder *_encoder;
    uint32_t _outgoingSsrc;
    rtp::RtpExtensionMap _outgoingExtensions;
    bool _sendingEnabled;
    bool _muted;
    uint16_t _sequenceNumber;
    uint32_t _timestamp;
    bool _markerPending;
    std::vector<int16_t> _inputAccumulator;
    rtp::RtpSendStatistics _sendStatistics;
    float _localPeak;
    bool _localVoice;
    uint32_t _inputFrames;
    uint32_t _sentPackets;

    pthread_mutex_t _sourcesMutex;
    std::map<uint32_t, std::shared_ptr<Source> > _sources;
    std::map<uint32_t, float> _volumes;
    int64_t _lastSelectionMicros;
    uint32_t _receivedPackets;

    std::deque<BroadcastFrame *> _broadcastFrames;
    std::map<uint32_t, float> _broadcastPeaks;
    bool _broadcastActive;

    pthread_mutex_t _outputMutex;
    pthread_cond_t _outputCondition;
    pthread_t _mixerThread;
    bool _mixerStarted;
    bool _stopping;
    std::deque<std::vector<int16_t> > _mixedFrames;
    uint32_t _mixedFrameCount;
    uint32_t _audibleFrames;
    uint32_t _outputFrames;
    uint32_t _outputUnderruns;
};

}
}

#endif
