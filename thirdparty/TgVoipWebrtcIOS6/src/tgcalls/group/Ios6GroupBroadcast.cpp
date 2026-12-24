#include "group/Ios6GroupBroadcast.h"

extern "C" {
#include "opus_multistream.h"
}

#include <stdlib.h>
#include <string.h>

namespace tgcalls {
namespace group {

namespace {

const int kMaxInFlight = 3;
const int64_t kBufferAheadMilliseconds = 4000;
const int64_t kLiveOffsetMilliseconds = 2000;
const int64_t kNotReadyRetryMicros = 400000;
const int64_t kTimeRetryMicros = 1000000;
const int kMaxAttempts = 12;
const int kMaxDecodedChannels = 64;

uint32_t ReadLE32(const uint8_t *p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

uint16_t ReadLE16(const uint8_t *p) {
    return (uint16_t)(p[0] | (p[1] << 8));
}

int Base64Value(char c) {
    if (c >= 'A' && c <= 'Z') return c - 'A';
    if (c >= 'a' && c <= 'z') return c - 'a' + 26;
    if (c >= '0' && c <= '9') return c - '0' + 52;
    if (c == '+' || c == '-') return 62;
    if (c == '/' || c == '_') return 63;
    return -1;
}

std::vector<uint8_t> DecodeBase64(const std::string &text) {
    std::vector<uint8_t> result;
    uint32_t accumulator = 0;
    int bits = 0;
    for (size_t i = 0; i < text.size(); ++i) {
        const int value = Base64Value(text[i]);
        if (value < 0) {
            continue;
        }
        accumulator = (accumulator << 6) | (uint32_t)value;
        bits += 6;
        if (bits >= 8) {
            bits -= 8;
            result.push_back((uint8_t)(accumulator >> bits));
        }
    }
    return result;
}

bool ExtractOggPackets(const std::vector<uint8_t> &data, std::vector<std::vector<uint8_t> > *packets) {
    size_t offset = 0;
    std::vector<uint8_t> current;
    bool hasCurrent = false;
    uint32_t serial = 0;
    bool hasSerial = false;
    while (offset + 27 <= data.size()) {
        if (memcmp(&data[offset], "OggS", 4) != 0 || data[offset + 4] != 0) {
            return !packets->empty();
        }
        const uint8_t headerType = data[offset + 5];
        const uint32_t pageSerial = ReadLE32(&data[offset + 14]);
        const size_t segments = data[offset + 26];
        if (offset + 27 + segments > data.size()) {
            break;
        }
        const uint8_t *table = &data[offset + 27];
        size_t pageSize = 0;
        for (size_t i = 0; i < segments; ++i) {
            pageSize += table[i];
        }
        size_t body = offset + 27 + segments;
        if (body + pageSize > data.size()) {
            break;
        }
        if (!hasSerial) {
            hasSerial = true;
            serial = pageSerial;
        }
        if (pageSerial == serial) {
            if ((headerType & 0x01) == 0 && hasCurrent) {
                current.clear();
                hasCurrent = false;
            }
            for (size_t i = 0; i < segments; ++i) {
                const size_t length = table[i];
                current.insert(current.end(), data.begin() + body, data.begin() + body + length);
                hasCurrent = true;
                body += length;
                if (length < 255) {
                    packets->push_back(current);
                    current.clear();
                    hasCurrent = false;
                }
            }
        }
        offset = offset + 27 + segments + pageSize;
    }
    return !packets->empty();
}

}

Ios6GroupBroadcast::Ios6GroupBroadcast(const std::shared_ptr<Ios6GroupAudio> &audio, RequestPart requestPart, RequestCurrentTime requestCurrentTime, RejoinNeeded rejoinNeeded) :
_audio(audio),
_requestPart(requestPart),
_requestCurrentTime(requestCurrentTime),
_rejoinNeeded(rejoinNeeded),
_state(StateIdle),
_segmentDurationMilliseconds(1000),
_nextRequestTimestamp(0),
_nextPlayTimestamp(0),
_timeRetryMicros(0),
_decoder(0),
_decoderChannels(0),
_decoderStreams(0),
_decoderCoupled(0) {
}

Ios6GroupBroadcast::~Ios6GroupBroadcast() {
    resetDecoder();
}

void Ios6GroupBroadcast::resetDecoder() {
    if (_decoder != 0) {
        opus_multistream_decoder_destroy(_decoder);
        _decoder = 0;
    }
    _decoderChannels = 0;
    _decoderStreams = 0;
    _decoderCoupled = 0;
    _decoderMapping.clear();
}

void Ios6GroupBroadcast::start(int64_t nowMicros) {
    if (_state != StateIdle) {
        return;
    }
    _audio->resetIncoming();
    requestTime(nowMicros);
}

void Ios6GroupBroadcast::stop() {
    _state = StateIdle;
    _pending.clear();
    _decoded.clear();
    _timeRetryMicros = 0;
    resetDecoder();
    _audio->resetBroadcast();
}

void Ios6GroupBroadcast::requestTime(int64_t nowMicros) {
    _state = StateWaitingForTime;
    _pending.clear();
    _decoded.clear();
    _timeRetryMicros = nowMicros + kTimeRetryMicros * 4;
    if (_requestCurrentTime) {
        _requestCurrentTime();
    }
}

void Ios6GroupBroadcast::handleCurrentTime(int64_t timestampMilliseconds, int64_t nowMicros) {
    if (_state != StateWaitingForTime) {
        return;
    }
    if (timestampMilliseconds <= 0) {
        _timeRetryMicros = nowMicros + kTimeRetryMicros;
        return;
    }
    _timeRetryMicros = 0;
    _state = StateRunning;
    const int64_t aligned = (timestampMilliseconds / _segmentDurationMilliseconds) * _segmentDurationMilliseconds - kLiveOffsetMilliseconds;
    _nextRequestTimestamp = aligned;
    _nextPlayTimestamp = aligned;
    resetDecoder();
    _audio->resetBroadcast();
    schedule(nowMicros);
}

void Ios6GroupBroadcast::schedule(int64_t nowMicros) {
    if (_state != StateRunning) {
        return;
    }
    int inFlight = 0;
    for (std::map<int64_t, PendingRequest>::iterator it = _pending.begin(); it != _pending.end(); ++it) {
        if (it->second.inFlight) {
            ++inFlight;
        } else if (it->second.retryMicros <= nowMicros && inFlight < kMaxInFlight) {
            it->second.inFlight = true;
            ++it->second.attempts;
            ++inFlight;
            if (_requestPart) {
                _requestPart(it->first, _segmentDurationMilliseconds);
            }
        }
    }
    for (;;) {
        const int64_t planned = (int64_t)_audio->broadcastBufferedMilliseconds() + (int64_t)(_decoded.size() + _pending.size()) * _segmentDurationMilliseconds;
        if (inFlight >= kMaxInFlight || planned >= kBufferAheadMilliseconds) {
            break;
        }
        PendingRequest request;
        request.timestampMilliseconds = _nextRequestTimestamp;
        request.retryMicros = 0;
        request.attempts = 1;
        request.inFlight = true;
        _pending.insert(std::make_pair(_nextRequestTimestamp, request));
        const int64_t timestamp = _nextRequestTimestamp;
        _nextRequestTimestamp += _segmentDurationMilliseconds;
        ++inFlight;
        if (_requestPart) {
            _requestPart(timestamp, _segmentDurationMilliseconds);
        }
    }
}

void Ios6GroupBroadcast::handlePart(const GroupBroadcastPart &part, int64_t nowMicros) {
    if (_state != StateRunning) {
        return;
    }
    std::map<int64_t, PendingRequest>::iterator pending = _pending.find(part.timestampMilliseconds);
    if (pending == _pending.end()) {
        return;
    }
    switch (part.status) {
        case GroupBroadcastPart::StatusSuccess: {
            _pending.erase(pending);
            DecodedPart decoded;
            if (!decodePart(part.data, &decoded)) {
                decoded.frames.clear();
            }
            _decoded.insert(std::make_pair(part.timestampMilliseconds, decoded));
            flush();
            break;
        }
        case GroupBroadcastPart::StatusNotReady: {
            pending->second.inFlight = false;
            if (pending->second.attempts >= kMaxAttempts) {
                _pending.erase(pending);
                _decoded.insert(std::make_pair(part.timestampMilliseconds, DecodedPart()));
                flush();
            } else {
                pending->second.retryMicros = nowMicros + kNotReadyRetryMicros;
            }
            break;
        }
        case GroupBroadcastPart::StatusResyncNeeded:
            requestTime(nowMicros);
            return;
        case GroupBroadcastPart::StatusRejoinNeeded:
            _state = StateIdle;
            _pending.clear();
            if (_rejoinNeeded) {
                _rejoinNeeded();
            }
            return;
    }
    schedule(nowMicros);
}

void Ios6GroupBroadcast::flush() {
    for (;;) {
        std::map<int64_t, DecodedPart>::iterator it = _decoded.find(_nextPlayTimestamp);
        if (it == _decoded.end()) {
            if (!_decoded.empty() && _decoded.begin()->first > _nextPlayTimestamp && _pending.find(_nextPlayTimestamp) == _pending.end()) {
                _nextPlayTimestamp = _decoded.begin()->first;
                continue;
            }
            break;
        }
        if (it->second.frames.empty()) {
            std::vector<GroupBroadcastChannelFrame> silence;
            for (int64_t i = 0; i < _segmentDurationMilliseconds / 10; ++i) {
                _audio->pushBroadcastFrame(silence);
            }
        } else {
            for (size_t i = 0; i < it->second.frames.size(); ++i) {
                _audio->pushBroadcastFrame(it->second.frames[i]);
            }
        }
        _decoded.erase(it);
        _nextPlayTimestamp += _segmentDurationMilliseconds;
    }
}

bool Ios6GroupBroadcast::decodePart(const std::vector<uint8_t> &data, DecodedPart *result) {
    std::vector<std::vector<uint8_t> > packets;
    if (!ExtractOggPackets(data, &packets) || packets.size() < 2) {
        return false;
    }
    const std::vector<uint8_t> &head = packets[0];
    if (head.size() < 19 || memcmp(&head[0], "OpusHead", 8) != 0) {
        return false;
    }
    const int channels = head[9];
    const int preSkip = ReadLE16(&head[10]);
    const int family = head[18];
    int streams = 1;
    int coupled = channels == 2 ? 1 : 0;
    std::vector<uint8_t> mapping;
    if (family == 0) {
        if (channels < 1 || channels > 2) {
            return false;
        }
        mapping.push_back(0);
        if (channels == 2) {
            mapping.push_back(1);
        }
    } else {
        if (head.size() < 21 + (size_t)channels || channels < 1 || channels > kMaxDecodedChannels) {
            return false;
        }
        streams = head[19];
        coupled = head[20];
        mapping.assign(head.begin() + 21, head.begin() + 21 + channels);
    }
    if (_decoder == 0 || _decoderChannels != channels || _decoderStreams != streams || _decoderCoupled != coupled || _decoderMapping != mapping) {
        resetDecoder();
        int error = 0;
        _decoder = opus_multistream_decoder_create(Ios6GroupAudio::kSampleRate, channels, streams, coupled, &mapping[0], &error);
        if (error != OPUS_OK || _decoder == 0) {
            _decoder = 0;
            return false;
        }
        _decoderChannels = channels;
        _decoderStreams = streams;
        _decoderCoupled = coupled;
        _decoderMapping = mapping;
    }

    std::vector<ChannelUpdate> updates;
    const std::vector<uint8_t> &tags = packets[1];
    if (tags.size() >= 16 && memcmp(&tags[0], "OpusTags", 8) == 0) {
        size_t offset = 8;
        const uint32_t vendorLength = ReadLE32(&tags[offset]);
        offset += 4 + vendorLength;
        if (offset + 4 <= tags.size()) {
            const uint32_t count = ReadLE32(&tags[offset]);
            offset += 4;
            for (uint32_t i = 0; i < count && offset + 4 <= tags.size(); ++i) {
                const uint32_t length = ReadLE32(&tags[offset]);
                offset += 4;
                if (offset + length > tags.size()) {
                    break;
                }
                const std::string comment((const char *)&tags[offset], length);
                offset += length;
                static const char key[] = "TG_META=";
                if (comment.compare(0, sizeof(key) - 1, key) != 0) {
                    continue;
                }
                const std::vector<uint8_t> meta = DecodeBase64(comment.substr(sizeof(key) - 1));
                if (meta.size() < 8) {
                    continue;
                }
                const uint32_t updateCount = ReadLE32(&meta[4]);
                size_t metaOffset = 8;
                for (uint32_t j = 0; j < updateCount && metaOffset + 12 <= meta.size(); ++j) {
                    ChannelUpdate update;
                    update.frameIndex = (int)ReadLE32(&meta[metaOffset]);
                    update.channel = (int)ReadLE32(&meta[metaOffset + 4]);
                    update.ssrc = ReadLE32(&meta[metaOffset + 8]);
                    metaOffset += 12;
                    updates.push_back(update);
                }
            }
        }
    }

    std::vector<int16_t> pcm;
    std::vector<int16_t> buffer((size_t)channels * 5760);
    int skip = preSkip;
    for (size_t i = 2; i < packets.size(); ++i) {
        const int decoded = opus_multistream_decode(_decoder, &packets[i][0], (opus_int32)packets[i].size(), &buffer[0], 5760, 0);
        if (decoded <= 0) {
            continue;
        }
        int start = 0;
        if (skip > 0) {
            start = skip < decoded ? skip : decoded;
            skip -= start;
        }
        pcm.insert(pcm.end(), buffer.begin() + (size_t)start * channels, buffer.begin() + (size_t)decoded * channels);
    }

    const size_t frameCount = pcm.size() / ((size_t)channels * Ios6GroupAudio::kBroadcastFrameSamples);
    std::vector<std::pair<uint32_t, int> > mappingState;
    for (size_t frame = 0; frame < frameCount; ++frame) {
        for (size_t u = 0; u < updates.size(); ++u) {
            if ((size_t)updates[u].frameIndex != frame) {
                continue;
            }
            bool exists = false;
            for (int k = (int)mappingState.size() - 1; k >= 0; --k) {
                if (mappingState[k].first == updates[u].ssrc && mappingState[k].second == updates[u].channel) {
                    exists = true;
                    break;
                }
                if (mappingState[k].first == updates[u].ssrc || mappingState[k].second == updates[u].channel) {
                    mappingState.erase(mappingState.begin() + k);
                }
            }
            if (!exists) {
                mappingState.push_back(std::make_pair(updates[u].ssrc, updates[u].channel));
            }
        }
        std::vector<GroupBroadcastChannelFrame> channelsFrame;
        const int16_t *base = &pcm[frame * (size_t)channels * Ios6GroupAudio::kBroadcastFrameSamples];
        if (updates.empty()) {
            for (int c = 0; c < channels; ++c) {
                GroupBroadcastChannelFrame channelFrame;
                channelFrame.ssrc = (uint32_t)(c + 1);
                channelFrame.samples.resize(Ios6GroupAudio::kBroadcastFrameSamples);
                for (int s = 0; s < Ios6GroupAudio::kBroadcastFrameSamples; ++s) {
                    channelFrame.samples[s] = base[s * channels + c];
                }
                channelsFrame.push_back(channelFrame);
            }
        } else {
            for (size_t m = 0; m < mappingState.size(); ++m) {
                const int c = mappingState[m].second;
                if (c < 0 || c >= channels) {
                    continue;
                }
                GroupBroadcastChannelFrame channelFrame;
                channelFrame.ssrc = mappingState[m].first;
                channelFrame.samples.resize(Ios6GroupAudio::kBroadcastFrameSamples);
                for (int s = 0; s < Ios6GroupAudio::kBroadcastFrameSamples; ++s) {
                    channelFrame.samples[s] = base[s * channels + c];
                }
                channelsFrame.push_back(channelFrame);
            }
        }
        result->frames.push_back(channelsFrame);
    }
    return !result->frames.empty();
}

void Ios6GroupBroadcast::tick(int64_t nowMicros) {
    if (_state == StateWaitingForTime) {
        if (_timeRetryMicros != 0 && nowMicros >= _timeRetryMicros) {
            requestTime(nowMicros);
        }
        return;
    }
    if (_state == StateRunning) {
        schedule(nowMicros);
    }
}

int64_t Ios6GroupBroadcast::nextTimeoutMicros() const {
    if (_state == StateWaitingForTime) {
        return _timeRetryMicros;
    }
    if (_state != StateRunning) {
        return 0;
    }
    int64_t next = 0;
    for (std::map<int64_t, PendingRequest>::const_iterator it = _pending.begin(); it != _pending.end(); ++it) {
        if (!it->second.inFlight && (next == 0 || it->second.retryMicros < next)) {
            next = it->second.retryMicros;
        }
    }
    return next;
}

}
}
