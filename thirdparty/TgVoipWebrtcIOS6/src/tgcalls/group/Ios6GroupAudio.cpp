#include "group/Ios6GroupAudio.h"

#include "rtp/RtpTime.h"

#include "../../../../../submodules/libtgvoip/audio/AudioInput.h"
#include "../../../../../submodules/libtgvoip/audio/AudioOutput.h"
#include "../../../../../submodules/libtgvoip/os/darwin/AudioUnitIO.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

#include <algorithm>

namespace tgcalls {
namespace group {

namespace {

const uint8_t kOpusPayloadType = 111;
const int kMaxOpusFrameSamples = 5760;
const int64_t kMinTargetTicks = 2880;
const int64_t kMaxTargetTicks = 19200;
const int64_t kReanchorTicks = 48000;
const int64_t kSourceSilenceMicros = 1000000;
const int64_t kSourceExpiryMicros = 8000000;
const int64_t kSelectionIntervalMicros = 200000;
const size_t kMixedFrameQueue = 2;
const size_t kMaxBroadcastFrames = 600;

class ScopedLock {
public:
    explicit ScopedLock(pthread_mutex_t *mutex) : _mutex(mutex) { pthread_mutex_lock(_mutex); }
    ~ScopedLock() { pthread_mutex_unlock(_mutex); }

private:
    ScopedLock(const ScopedLock &) = delete;
    ScopedLock &operator=(const ScopedLock &) = delete;

    pthread_mutex_t *_mutex;
};

float PeakLevel(const int16_t *samples, size_t count) {
    int peak = 0;
    for (size_t i = 0; i < count; ++i) {
        const int value = samples[i] < 0 ? -(int)samples[i] : (int)samples[i];
        if (value > peak) {
            peak = value;
        }
    }
    return (float)peak / 32767.0f;
}

uint8_t RmsDbov(const int16_t *samples, size_t count, bool *voice) {
    double energy = 0.0;
    for (size_t i = 0; i < count; ++i) {
        energy += (double)samples[i] * (double)samples[i];
    }
    const double rms = count != 0 ? sqrt(energy / (double)count) : 0.0;
    *voice = rms > 180.0;
    if (rms < 1.0) {
        return 127;
    }
    const double dbov = -20.0 * log10(rms / 32767.0);
    if (dbov < 0.0) {
        return 0;
    }
    if (dbov > 127.0) {
        return 127;
    }
    return (uint8_t)dbov;
}

float LevelFromDbov(uint8_t dbov) {
    const float level = powf(10.0f, (20.0f - (float)dbov) / 20.0f);
    return level > 1.0f ? 1.0f : level;
}

}

class Ios6GroupAudio::Source {
public:
    explicit Source(uint32_t ssrc) :
    _ssrc(ssrc),
    _decoder(0),
    _hasUnwrap(false),
    _lastTimestamp(0),
    _cycles(0),
    _nextTimestamp(0),
    _playing(false),
    _pcmOffset(0),
    _jitterTicks(0.0),
    _hasTransit(false),
    _lastTransit(0),
    _lastPacketMicros(0),
    _peak(0.0f),
    _voice(false),
    _extensionDbov(127),
    _hasExtensionLevel(false),
    _decoding(true) {
        pthread_mutex_init(&_mutex, 0);
        _statistics.reset(ssrc, kSampleRate);
    }

    ~Source() {
        if (_decoder != 0) {
            opus_decoder_destroy(_decoder);
        }
        pthread_mutex_destroy(&_mutex);
    }

    uint32_t ssrc() const { return _ssrc; }

    void insert(const rtp::RtpPacketView &packet, int64_t arrivalMicros, bool hasLevel, bool voice, uint8_t dbov) {
        ScopedLock lock(&_mutex);
        _lastPacketMicros = arrivalMicros;
        _statistics.onPacket(packet.sequenceNumber(), packet.timestamp(), arrivalMicros, packet.size(), false);
        if (hasLevel) {
            _hasExtensionLevel = true;
            _extensionDbov = dbov;
            if (voice) {
                _voice = true;
            }
        }
        if (!_decoding || packet.payloadSize() == 0) {
            return;
        }
        const int64_t timestamp = unwrap(packet.timestamp());
        const int64_t arrivalTicks = arrivalMicros * kSampleRate / 1000000;
        const int64_t transit = arrivalTicks - timestamp;
        if (_hasTransit) {
            int64_t delta = transit - _lastTransit;
            if (delta < 0) {
                delta = -delta;
            }
            if (delta < kReanchorTicks) {
                _jitterTicks += ((double)delta - _jitterTicks) / 16.0;
            }
        }
        _hasTransit = true;
        _lastTransit = transit;
        if (_playing && timestamp < _nextTimestamp) {
            return;
        }
        if (_packets.size() >= 64) {
            _packets.erase(_packets.begin());
        }
        _packets[timestamp] = std::vector<uint8_t>(packet.payload(), packet.payload() + packet.payloadSize());
    }

    bool render(int16_t *output, size_t count, float *peak) {
        ScopedLock lock(&_mutex);
        if (!_decoding) {
            return false;
        }
        while (_pcm.size() - _pcmOffset < count) {
            if (!produce()) {
                break;
            }
        }
        const size_t available = _pcm.size() - _pcmOffset;
        if (available < count) {
            return false;
        }
        memcpy(output, &_pcm[_pcmOffset], count * sizeof(int16_t));
        _pcmOffset += count;
        if (_pcmOffset >= 4096) {
            _pcm.erase(_pcm.begin(), _pcm.begin() + _pcmOffset);
            _pcmOffset = 0;
        }
        const float framePeak = PeakLevel(output, count);
        if (framePeak > _peak) {
            _peak = framePeak;
        }
        *peak = framePeak;
        return true;
    }

    void takeLevel(float *level, bool *voice, bool *hasActivity, int64_t nowMicros) {
        ScopedLock lock(&_mutex);
        *hasActivity = nowMicros - _lastPacketMicros < kSourceSilenceMicros;
        if (_decoding) {
            *level = _peak;
            *voice = _hasExtensionLevel ? _voice : _peak > 0.05f;
        } else {
            *level = _hasExtensionLevel ? LevelFromDbov(_extensionDbov) : 0.0f;
            *voice = _voice;
        }
        if (!*hasActivity) {
            *level = 0.0f;
            *voice = false;
        }
        _peak = 0.0f;
        _voice = false;
    }

    int64_t lastPacketMicros() {
        ScopedLock lock(&_mutex);
        return _lastPacketMicros;
    }

    uint8_t loudness() {
        ScopedLock lock(&_mutex);
        return _hasExtensionLevel ? _extensionDbov : 127;
    }

    bool isDecoding() {
        ScopedLock lock(&_mutex);
        return _decoding;
    }

    void setDecoding(bool decoding) {
        ScopedLock lock(&_mutex);
        if (_decoding == decoding) {
            return;
        }
        _decoding = decoding;
        resetPlayout();
        if (!decoding && _decoder != 0) {
            opus_decoder_destroy(_decoder);
            _decoder = 0;
        }
    }

    void reset() {
        ScopedLock lock(&_mutex);
        resetPlayout();
    }

    bool makeReportBlock(int64_t nowMicros, rtp::RtcpReportBlock *block) {
        ScopedLock lock(&_mutex);
        return _statistics.hasPackets() && _statistics.makeReportBlock(nowMicros, block);
    }

    void onSenderReport(const rtp::RtcpSenderInfo &info, int64_t arrivalMicros) {
        ScopedLock lock(&_mutex);
        _statistics.onSenderReport(info, arrivalMicros);
    }

private:
    int64_t unwrap(uint32_t timestamp) {
        if (!_hasUnwrap) {
            _hasUnwrap = true;
            _lastTimestamp = timestamp;
            return (int64_t)timestamp;
        }
        const int32_t delta = (int32_t)(timestamp - _lastTimestamp);
        if (delta > 0 && timestamp < _lastTimestamp) {
            ++_cycles;
        } else if (delta < 0 && timestamp > _lastTimestamp) {
            return (_cycles - 1) * 4294967296LL + (int64_t)timestamp;
        }
        if (delta > 0) {
            _lastTimestamp = timestamp;
        }
        return _cycles * 4294967296LL + (int64_t)timestamp;
    }

    void resetPlayout() {
        _packets.clear();
        _pcm.clear();
        _pcmOffset = 0;
        _playing = false;
        _hasTransit = false;
        _jitterTicks = 0.0;
        if (_decoder != 0) {
            opus_decoder_ctl(_decoder, OPUS_RESET_STATE);
        }
    }

    int64_t targetDelayTicks() const {
        int64_t target = (int64_t)(_jitterTicks * 3.0) + kFrameSamples;
        if (target < kMinTargetTicks) {
            target = kMinTargetTicks;
        }
        if (target > kMaxTargetTicks) {
            target = kMaxTargetTicks;
        }
        return target;
    }

    int64_t bufferedTicks() const {
        if (_packets.empty()) {
            return 0;
        }
        std::map<int64_t, std::vector<uint8_t> >::const_reverse_iterator last = _packets.rbegin();
        int samples = opus_packet_get_nb_samples(&last->second[0], (opus_int32)last->second.size(), kSampleRate);
        if (samples <= 0) {
            samples = kFrameSamples;
        }
        const int64_t start = _playing ? _nextTimestamp : _packets.begin()->first;
        return last->first + samples - start;
    }

    bool ensureDecoder() {
        if (_decoder != 0) {
            return true;
        }
        int error = 0;
        _decoder = opus_decoder_create(kSampleRate, 1, &error);
        if (error != OPUS_OK) {
            _decoder = 0;
        }
        return _decoder != 0;
    }

    bool decode(const uint8_t *data, size_t size, int frameSize, bool fec) {
        if (!ensureDecoder()) {
            return false;
        }
        const size_t offset = _pcm.size();
        _pcm.resize(offset + kMaxOpusFrameSamples);
        const int decoded = opus_decode(_decoder, data, (opus_int32)size, &_pcm[offset], frameSize, fec ? 1 : 0);
        if (decoded <= 0) {
            _pcm.resize(offset);
            return false;
        }
        _pcm.resize(offset + (size_t)decoded);
        _nextTimestamp += decoded;
        return true;
    }

    bool produce() {
        if (!_playing) {
            if (_packets.empty() || bufferedTicks() < targetDelayTicks()) {
                return false;
            }
            _playing = true;
            _nextTimestamp = _packets.begin()->first;
        }
        if (_packets.empty()) {
            _playing = false;
            return false;
        }
        const int64_t excess = bufferedTicks() - targetDelayTicks() - kMaxTargetTicks / 2;
        if (excess > 0) {
            while (!_packets.empty() && _packets.begin()->first < _nextTimestamp + excess) {
                _packets.erase(_packets.begin());
            }
            if (_packets.empty()) {
                _playing = false;
                return false;
            }
            _nextTimestamp = _packets.begin()->first;
            if (_decoder != 0) {
                opus_decoder_ctl(_decoder, OPUS_RESET_STATE);
            }
        }
        std::map<int64_t, std::vector<uint8_t> >::iterator first = _packets.begin();
        while (first != _packets.end() && first->first < _nextTimestamp) {
            _packets.erase(first);
            first = _packets.begin();
        }
        if (first == _packets.end()) {
            _playing = false;
            return false;
        }
        const int64_t gap = first->first - _nextTimestamp;
        if (gap == 0) {
            std::vector<uint8_t> payload;
            payload.swap(first->second);
            _packets.erase(first);
            if (!decode(&payload[0], payload.size(), kMaxOpusFrameSamples, false)) {
                return decode(0, 0, kFrameSamples, false);
            }
            return true;
        }
        if (gap >= kReanchorTicks) {
            _nextTimestamp = first->first;
            if (_decoder != 0) {
                opus_decoder_ctl(_decoder, OPUS_RESET_STATE);
            }
            return true;
        }
        const int nextSamples = opus_packet_get_nb_samples(&first->second[0], (opus_int32)first->second.size(), kSampleRate);
        if (nextSamples > 0 && gap <= nextSamples && gap % 480 == 0) {
            return decode(&first->second[0], first->second.size(), (int)gap, true);
        }
        const int concealment = gap > kFrameSamples ? kFrameSamples : (int)(gap - gap % 480);
        if (concealment <= 0) {
            _nextTimestamp = first->first;
            return true;
        }
        return decode(0, 0, concealment, false);
    }

    uint32_t _ssrc;
    pthread_mutex_t _mutex;
    OpusDecoder *_decoder;
    std::map<int64_t, std::vector<uint8_t> > _packets;
    bool _hasUnwrap;
    uint32_t _lastTimestamp;
    int64_t _cycles;
    int64_t _nextTimestamp;
    bool _playing;
    std::vector<int16_t> _pcm;
    size_t _pcmOffset;
    double _jitterTicks;
    bool _hasTransit;
    int64_t _lastTransit;
    int64_t _lastPacketMicros;
    float _peak;
    bool _voice;
    uint8_t _extensionDbov;
    bool _hasExtensionLevel;
    bool _decoding;
    rtp::RtpReceiveStatistics _statistics;
};

struct Ios6GroupAudio::BroadcastFrame {
    std::vector<GroupBroadcastChannelFrame> channels;
};

Ios6GroupAudio::Ios6GroupAudio(const GroupAudioConfiguration &configuration, const std::shared_ptr<rtp::MediaPacketSink> &sink) :
_configuration(configuration),
_sink(sink),
_started(false),
_inputEnabled(false),
_audioUnitFailed(false),
_encoder(0),
_outgoingSsrc(0),
_sendingEnabled(false),
_muted(true),
_sequenceNumber((uint16_t)arc4random()),
_timestamp(arc4random()),
_markerPending(true),
_localPeak(0.0f),
_localVoice(false),
_inputFrames(0),
_sentPackets(0),
_lastSelectionMicros(0),
_receivedPackets(0),
_broadcastActive(false),
_mixerStarted(false),
_stopping(false),
_mixedFrameCount(0),
_audibleFrames(0),
_outputFrames(0),
_outputUnderruns(0) {
    pthread_mutex_init(&_outgoingMutex, 0);
    pthread_mutex_init(&_sourcesMutex, 0);
    pthread_mutex_init(&_outputMutex, 0);
    pthread_cond_init(&_outputCondition, 0);
    if (_configuration.frameDurationMs != 20 && _configuration.frameDurationMs != 40 && _configuration.frameDurationMs != 60) {
        _configuration.frameDurationMs = 20;
    }
    if (_configuration.maxDecodedSources == 0) {
        _configuration.maxDecodedSources = 1;
    }
}

Ios6GroupAudio::~Ios6GroupAudio() {
    if (_audioInput) {
        _audioInput->Stop();
        _audioInput->SetCallback(0, 0);
    }
    if (_audioOutput) {
        _audioOutput->Stop();
        _audioOutput->SetCallback(0, 0);
    }
    if (_audioUnit) {
        _audioUnit->Stop();
    }
    {
        ScopedLock lock(&_outputMutex);
        _stopping = true;
        pthread_cond_broadcast(&_outputCondition);
    }
    if (_mixerStarted) {
        pthread_join(_mixerThread, 0);
    }
    _audioInput.reset();
    _audioOutput.reset();
    _audioUnit.reset();
    {
        ScopedLock lock(&_outgoingMutex);
        if (_encoder != 0) {
            opus_encoder_destroy(_encoder);
            _encoder = 0;
        }
    }
    {
        ScopedLock lock(&_sourcesMutex);
        _sources.clear();
        while (!_broadcastFrames.empty()) {
            delete _broadcastFrames.front();
            _broadcastFrames.pop_front();
        }
    }
    pthread_cond_destroy(&_outputCondition);
    pthread_mutex_destroy(&_outputMutex);
    pthread_mutex_destroy(&_sourcesMutex);
    pthread_mutex_destroy(&_outgoingMutex);
}

void Ios6GroupAudio::start(bool enableInput) {
    if (_started) {
        setInputEnabled(enableInput);
        return;
    }
    _started = true;
    int error = 0;
    OpusEncoder *encoder = opus_encoder_create(kSampleRate, 1, OPUS_APPLICATION_VOIP, &error);
    if (encoder != 0 && error == OPUS_OK) {
        opus_encoder_ctl(encoder, OPUS_SET_BITRATE(_configuration.encoderBitrate));
        opus_encoder_ctl(encoder, OPUS_SET_COMPLEXITY(_configuration.encoderComplexity));
        opus_encoder_ctl(encoder, OPUS_SET_SIGNAL(OPUS_SIGNAL_VOICE));
        opus_encoder_ctl(encoder, OPUS_SET_INBAND_FEC(1));
        opus_encoder_ctl(encoder, OPUS_SET_PACKET_LOSS_PERC(10));
    } else {
        encoder = 0;
    }
    {
        ScopedLock lock(&_outgoingMutex);
        _encoder = encoder;
    }
    _mixerStarted = pthread_create(&_mixerThread, 0, &Ios6GroupAudio::mixerEntry, this) == 0;
    _audioUnit.reset(new tgvoip::audio::AudioUnitIO());
    if (_audioUnit->IsFailed()) {
        _audioUnitFailed = true;
        return;
    }
    _audioOutput.reset(tgvoip::audio::AudioOutput::Create("default", _audioUnit.get()));
    _audioInput.reset(tgvoip::audio::AudioInput::Create("default", _audioUnit.get()));
    if (_audioOutput) {
        _audioOutput->Configure(kSampleRate, 16, 1);
        _audioOutput->SetCallback(&Ios6GroupAudio::outputCallback, this);
        _audioOutput->Start();
    }
    if (_audioInput) {
        _audioInput->Configure(kSampleRate, 16, 1);
        _audioInput->SetCallback(&Ios6GroupAudio::inputCallback, this);
    }
    setInputEnabled(enableInput);
}

void Ios6GroupAudio::setInputEnabled(bool enabled) {
    if (_inputEnabled == enabled) {
        return;
    }
    _inputEnabled = enabled;
    if (!_audioInput) {
        return;
    }
    if (enabled) {
        _audioInput->Start();
    } else {
        _audioInput->Stop();
    }
}

void Ios6GroupAudio::setOutgoing(uint32_t ssrc, const rtp::RtpExtensionMap &extensions) {
    ScopedLock lock(&_outgoingMutex);
    if (_outgoingSsrc != ssrc) {
        _sendStatistics.reset(ssrc, kSampleRate);
        _markerPending = true;
        _inputAccumulator.clear();
    }
    _outgoingSsrc = ssrc;
    _outgoingExtensions = extensions;
}

void Ios6GroupAudio::setSendingEnabled(bool enabled) {
    ScopedLock lock(&_outgoingMutex);
    if (_sendingEnabled != enabled) {
        _sendingEnabled = enabled;
        _markerPending = true;
        _inputAccumulator.clear();
    }
}

void Ios6GroupAudio::setMuted(bool muted) {
    ScopedLock lock(&_outgoingMutex);
    if (_muted != muted) {
        _muted = muted;
        _markerPending = true;
        _inputAccumulator.clear();
        if (!muted && _encoder != 0) {
            opus_encoder_ctl(_encoder, OPUS_RESET_STATE);
        }
    }
}

void Ios6GroupAudio::setVolume(uint32_t ssrc, float volume) {
    ScopedLock lock(&_sourcesMutex);
    if (volume < 0.0f) {
        volume = 0.0f;
    }
    if (volume > 2.0f) {
        volume = 2.0f;
    }
    if (volume > 0.999f && volume < 1.001f) {
        _volumes.erase(ssrc);
    } else {
        _volumes[ssrc] = volume;
    }
}

size_t Ios6GroupAudio::inputCallback(unsigned char *data, size_t length, void *context) {
    if (context != 0 && data != 0 && length == kFrameSamples * sizeof(int16_t)) {
        static_cast<Ios6GroupAudio *>(context)->handleInput((const int16_t *)data, kFrameSamples);
    }
    return 0;
}

size_t Ios6GroupAudio::outputCallback(unsigned char *data, size_t length, void *context) {
    if (context == 0 || data == 0) {
        return 0;
    }
    static_cast<Ios6GroupAudio *>(context)->fillOutput((int16_t *)data, length / sizeof(int16_t));
    return length;
}

void Ios6GroupAudio::handleInput(const int16_t *samples, size_t count) {
    ScopedLock lock(&_outgoingMutex);
    ++_inputFrames;
    if (_muted || !_sendingEnabled || _encoder == 0 || _outgoingSsrc == 0) {
        _timestamp += (uint32_t)count;
        _localPeak = 0.0f;
        return;
    }
    const float peak = PeakLevel(samples, count);
    if (peak > _localPeak) {
        _localPeak = peak;
    }
    _inputAccumulator.insert(_inputAccumulator.end(), samples, samples + count);
    const size_t frameSamples = (size_t)(_configuration.frameDurationMs * kSampleRate / 1000);
    if (_inputAccumulator.size() < frameSamples) {
        return;
    }
    encodeAndSend(&_inputAccumulator[0], frameSamples, rtp::MonotonicMicros());
    _inputAccumulator.erase(_inputAccumulator.begin(), _inputAccumulator.begin() + frameSamples);
}

void Ios6GroupAudio::encodeAndSend(const int16_t *samples, size_t count, int64_t nowMicros) {
    bool voice = false;
    const uint8_t dbov = RmsDbov(samples, count, &voice);
    if (voice) {
        _localVoice = true;
    }
    rtp::MediaPacketRef packet = rtp::AllocateMediaPacket();
    rtp::RtpPacketWriter writer(packet->data(), packet->capacity() - rtp::MediaPacket::kTailroom);
    writer.setHeader(kOpusPayloadType, _markerPending, _sequenceNumber, _timestamp, _outgoingSsrc);
    writer.addAudioLevel(_outgoingExtensions, voice, dbov);
    size_t absSendTimeOffset = 0;
    if (writer.addAbsSendTime(_outgoingExtensions, &absSendTimeOffset)) {
        packet->absSendTimeOffset = absSendTimeOffset;
    }
    size_t transportOffset = 0;
    if (writer.addTransportSequenceNumber(_outgoingExtensions, &transportOffset)) {
        packet->transportSequenceOffset = transportOffset;
    }
    uint8_t *payload = writer.payload();
    if (payload == 0) {
        _timestamp += (uint32_t)count;
        return;
    }
    const opus_int32 capacity = (opus_int32)std::min<size_t>(writer.payloadCapacity(), 1275);
    const int encoded = opus_encode(_encoder, samples, (int)count, payload, capacity);
    if (encoded <= 0) {
        _timestamp += (uint32_t)count;
        return;
    }
    const size_t size = writer.finish((size_t)encoded);
    if (size == 0) {
        _timestamp += (uint32_t)count;
        return;
    }
    packet->setSize(size);
    packet->kind = rtp::MediaPacketAudio;
    packet->ssrc = _outgoingSsrc;
    packet->sequenceNumber = _sequenceNumber;
    packet->timeMicros = nowMicros;
    _sendStatistics.onPacketSent(_timestamp, nowMicros, (size_t)encoded);
    _markerPending = false;
    ++_sentPackets;
    ++_sequenceNumber;
    _timestamp += (uint32_t)count;
    _sink->sendMediaPacket(std::move(packet));
}

void Ios6GroupAudio::handleIncomingRtp(const rtp::RtpPacketView &packet, const rtp::RtpExtensionMap &extensions, int64_t arrivalMicros) {
    if (packet.payloadType() != kOpusPayloadType) {
        return;
    }
    std::shared_ptr<Source> source;
    {
        ScopedLock lock(&_sourcesMutex);
        if (_broadcastActive) {
            return;
        }
        ++_receivedPackets;
        std::map<uint32_t, std::shared_ptr<Source> >::iterator it = _sources.find(packet.ssrc());
        if (it == _sources.end()) {
            source.reset(new Source(packet.ssrc()));
            size_t decodedCount = 0;
            for (it = _sources.begin(); it != _sources.end(); ++it) {
                if (it->second->isDecoding()) {
                    ++decodedCount;
                }
            }
            if (decodedCount >= _configuration.maxDecodedSources) {
                source->setDecoding(false);
            }
            _sources.insert(std::make_pair(packet.ssrc(), source));
        } else {
            source = it->second;
        }
    }
    bool voice = false;
    uint8_t dbov = 127;
    const bool hasLevel = extensions.readAudioLevel(packet, &voice, &dbov);
    source->insert(packet, arrivalMicros, hasLevel, voice, dbov);
}

void Ios6GroupAudio::resetIncoming() {
    ScopedLock lock(&_sourcesMutex);
    _sources.clear();
}

void Ios6GroupAudio::pushBroadcastFrame(const std::vector<GroupBroadcastChannelFrame> &channels) {
    BroadcastFrame *frame = new BroadcastFrame();
    frame->channels = channels;
    ScopedLock lock(&_sourcesMutex);
    _broadcastActive = true;
    if (_broadcastFrames.size() >= kMaxBroadcastFrames) {
        delete _broadcastFrames.front();
        _broadcastFrames.pop_front();
    }
    _broadcastFrames.push_back(frame);
}

void Ios6GroupAudio::resetBroadcast() {
    ScopedLock lock(&_sourcesMutex);
    while (!_broadcastFrames.empty()) {
        delete _broadcastFrames.front();
        _broadcastFrames.pop_front();
    }
    _broadcastPeaks.clear();
    _broadcastActive = false;
}

int Ios6GroupAudio::broadcastBufferedMilliseconds() {
    ScopedLock lock(&_sourcesMutex);
    return (int)_broadcastFrames.size() * 10;
}

void Ios6GroupAudio::fillOutput(int16_t *samples, size_t count) {
    ScopedLock lock(&_outputMutex);
    ++_outputFrames;
    if (!_mixedFrames.empty() && _mixedFrames.front().size() == count) {
        memcpy(samples, &_mixedFrames.front()[0], count * sizeof(int16_t));
        _mixedFrames.pop_front();
    } else {
        ++_outputUnderruns;
        memset(samples, 0, count * sizeof(int16_t));
    }
    pthread_cond_signal(&_outputCondition);
}

void *Ios6GroupAudio::mixerEntry(void *context) {
    static_cast<Ios6GroupAudio *>(context)->mixerLoop();
    return 0;
}

void Ios6GroupAudio::mixerLoop() {
    struct sched_param parameters;
    int policy = SCHED_OTHER;
    if (pthread_getschedparam(pthread_self(), &policy, &parameters) == 0) {
        parameters.sched_priority = sched_get_priority_max(policy);
        pthread_setschedparam(pthread_self(), policy, &parameters);
    }
    std::vector<int16_t> frame(kFrameSamples);
    pthread_mutex_lock(&_outputMutex);
    while (!_stopping) {
        if (_mixedFrames.size() < kMixedFrameQueue) {
            pthread_mutex_unlock(&_outputMutex);
            const bool audible = mixFrame(&frame[0]);
            pthread_mutex_lock(&_outputMutex);
            ++_mixedFrameCount;
            if (audible) {
                ++_audibleFrames;
            }
            _mixedFrames.push_back(frame);
            continue;
        }
        pthread_cond_wait(&_outputCondition, &_outputMutex);
    }
    pthread_mutex_unlock(&_outputMutex);
}

bool Ios6GroupAudio::mixFrame(int16_t *output) {
    bool audible = false;
    int32_t accumulator[kFrameSamples];
    memset(accumulator, 0, sizeof(accumulator));
    std::vector<std::shared_ptr<Source> > sources;
    std::map<uint32_t, float> volumes;
    BroadcastFrame *broadcast[2] = { 0, 0 };
    {
        ScopedLock lock(&_sourcesMutex);
        volumes = _volumes;
        if (_broadcastActive) {
            for (int i = 0; i < 2 && !_broadcastFrames.empty(); ++i) {
                broadcast[i] = _broadcastFrames.front();
                _broadcastFrames.pop_front();
            }
        } else {
            for (std::map<uint32_t, std::shared_ptr<Source> >::iterator it = _sources.begin(); it != _sources.end(); ++it) {
                sources.push_back(it->second);
            }
        }
    }
    if (broadcast[0] != 0) {
        std::map<uint32_t, float> peaks;
        for (int part = 0; part < 2; ++part) {
            if (broadcast[part] == 0) {
                continue;
            }
            const std::vector<GroupBroadcastChannelFrame> &channels = broadcast[part]->channels;
            for (size_t i = 0; i < channels.size(); ++i) {
                const GroupBroadcastChannelFrame &channel = channels[i];
                const size_t count = std::min<size_t>(channel.samples.size(), kBroadcastFrameSamples);
                if (count == 0) {
                    continue;
                }
                std::map<uint32_t, float>::const_iterator volume = volumes.find(channel.ssrc);
                const float gain = volume == volumes.end() ? 1.0f : volume->second;
                int32_t *target = accumulator + part * kBroadcastFrameSamples;
                for (size_t j = 0; j < count; ++j) {
                    target[j] += (int32_t)((float)channel.samples[j] * gain);
                }
                audible = true;
                const float peak = PeakLevel(&channel.samples[0], count);
                if (peak > peaks[channel.ssrc]) {
                    peaks[channel.ssrc] = peak;
                }
            }
            delete broadcast[part];
        }
        ScopedLock lock(&_sourcesMutex);
        for (std::map<uint32_t, float>::iterator it = peaks.begin(); it != peaks.end(); ++it) {
            float &stored = _broadcastPeaks[it->first];
            if (it->second > stored) {
                stored = it->second;
            }
        }
    } else {
        int16_t buffer[kFrameSamples];
        for (size_t i = 0; i < sources.size(); ++i) {
            float peak = 0.0f;
            if (!sources[i]->render(buffer, kFrameSamples, &peak)) {
                continue;
            }
            audible = true;
            std::map<uint32_t, float>::const_iterator volume = volumes.find(sources[i]->ssrc());
            if (volume == volumes.end()) {
                for (size_t j = 0; j < kFrameSamples; ++j) {
                    accumulator[j] += buffer[j];
                }
            } else {
                const float gain = volume->second;
                for (size_t j = 0; j < kFrameSamples; ++j) {
                    accumulator[j] += (int32_t)((float)buffer[j] * gain);
                }
            }
        }
    }
    for (size_t j = 0; j < kFrameSamples; ++j) {
        const int32_t value = accumulator[j];
        output[j] = (int16_t)(value > 32767 ? 32767 : (value < -32768 ? -32768 : value));
    }
    return audible;
}

void Ios6GroupAudio::updateDecodedSelection(int64_t nowMicros) {
    std::vector<std::shared_ptr<Source> > sources;
    {
        ScopedLock lock(&_sourcesMutex);
        for (std::map<uint32_t, std::shared_ptr<Source> >::iterator it = _sources.begin(); it != _sources.end();) {
            if (nowMicros - it->second->lastPacketMicros() > kSourceExpiryMicros) {
                _sources.erase(it++);
            } else {
                sources.push_back(it->second);
                ++it;
            }
        }
    }
    if (sources.size() <= _configuration.maxDecodedSources) {
        for (size_t i = 0; i < sources.size(); ++i) {
            sources[i]->setDecoding(true);
        }
        return;
    }
    std::vector<std::pair<int, size_t> > ranking;
    for (size_t i = 0; i < sources.size(); ++i) {
        int score = (int)sources[i]->loudness();
        if (nowMicros - sources[i]->lastPacketMicros() > kSourceSilenceMicros) {
            score += 256;
        } else if (sources[i]->isDecoding()) {
            score -= 6;
        }
        ranking.push_back(std::make_pair(score, i));
    }
    std::sort(ranking.begin(), ranking.end());
    for (size_t i = 0; i < ranking.size(); ++i) {
        sources[ranking[i].second]->setDecoding(i < _configuration.maxDecodedSources && ranking[i].first < 256);
    }
}

bool Ios6GroupAudio::makeSenderInfo(int64_t nowMicros, uint64_t ntpNow, rtp::RtcpSenderInfo *info) {
    ScopedLock lock(&_outgoingMutex);
    return _sendStatistics.makeSenderInfo(nowMicros, ntpNow, info);
}

size_t Ios6GroupAudio::makeReportBlocks(int64_t nowMicros, rtp::RtcpReportBlock *blocks, size_t capacity) {
    std::vector<std::shared_ptr<Source> > sources;
    {
        ScopedLock lock(&_sourcesMutex);
        for (std::map<uint32_t, std::shared_ptr<Source> >::iterator it = _sources.begin(); it != _sources.end(); ++it) {
            sources.push_back(it->second);
        }
    }
    size_t count = 0;
    for (size_t i = 0; i < sources.size() && count < capacity; ++i) {
        if (nowMicros - sources[i]->lastPacketMicros() < kSourceSilenceMicros && sources[i]->makeReportBlock(nowMicros, &blocks[count])) {
            ++count;
        }
    }
    return count;
}

void Ios6GroupAudio::onSenderReport(uint32_t ssrc, const rtp::RtcpSenderInfo &info, int64_t arrivalMicros) {
    std::shared_ptr<Source> source;
    {
        ScopedLock lock(&_sourcesMutex);
        std::map<uint32_t, std::shared_ptr<Source> >::iterator it = _sources.find(ssrc);
        if (it == _sources.end()) {
            return;
        }
        source = it->second;
    }
    source->onSenderReport(info, arrivalMicros);
}

Ios6GroupAudio::Statistics Ios6GroupAudio::statistics() {
    Statistics result;
    memset(&result, 0, sizeof(result));
    result.audioUnitFailed = _audioUnitFailed;
    {
        ScopedLock lock(&_outgoingMutex);
        result.inputFrames = _inputFrames;
        result.sentPackets = _sentPackets;
    }
    std::vector<std::shared_ptr<Source> > sources;
    {
        ScopedLock lock(&_sourcesMutex);
        result.receivedPackets = _receivedPackets;
        for (std::map<uint32_t, std::shared_ptr<Source> >::iterator it = _sources.begin(); it != _sources.end(); ++it) {
            sources.push_back(it->second);
        }
    }
    result.sources = (uint32_t)sources.size();
    for (size_t i = 0; i < sources.size(); ++i) {
        if (sources[i]->isDecoding()) {
            ++result.decodingSources;
        }
    }
    {
        ScopedLock lock(&_outputMutex);
        result.mixedFrames = _mixedFrameCount;
        result.audibleFrames = _audibleFrames;
        result.outputFrames = _outputFrames;
        result.outputUnderruns = _outputUnderruns;
    }
    return result;
}

void Ios6GroupAudio::collectLevels(std::vector<GroupAudioLevel> &levels, int64_t nowMicros) {
    levels.clear();
    if (nowMicros - _lastSelectionMicros >= kSelectionIntervalMicros) {
        _lastSelectionMicros = nowMicros;
        updateDecodedSelection(nowMicros);
    }
    {
        ScopedLock lock(&_outgoingMutex);
        GroupAudioLevel local;
        local.ssrc = 0;
        local.level = _muted || !_sendingEnabled ? 0.0f : _localPeak;
        local.voice = !_muted && _sendingEnabled && _localVoice;
        levels.push_back(local);
        _localPeak = 0.0f;
        _localVoice = false;
    }
    std::vector<std::shared_ptr<Source> > sources;
    {
        ScopedLock lock(&_sourcesMutex);
        if (_broadcastActive) {
            for (std::map<uint32_t, float>::iterator it = _broadcastPeaks.begin(); it != _broadcastPeaks.end(); ++it) {
                GroupAudioLevel level;
                level.ssrc = it->first;
                level.level = it->second;
                level.voice = it->second > 0.05f;
                levels.push_back(level);
            }
            _broadcastPeaks.clear();
            return;
        }
        for (std::map<uint32_t, std::shared_ptr<Source> >::iterator it = _sources.begin(); it != _sources.end(); ++it) {
            sources.push_back(it->second);
        }
    }
    for (size_t i = 0; i < sources.size(); ++i) {
        GroupAudioLevel level;
        bool hasActivity = false;
        level.ssrc = sources[i]->ssrc();
        sources[i]->takeLevel(&level.level, &level.voice, &hasActivity, nowMicros);
        if (hasActivity) {
            levels.push_back(level);
        }
    }
}

}
}
