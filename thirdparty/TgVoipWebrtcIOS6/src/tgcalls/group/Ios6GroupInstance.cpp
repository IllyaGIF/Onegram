#include "group/Ios6GroupInstance.h"

#include "group/Ios6GroupAudio.h"
#include "group/Ios6GroupBroadcast.h"
#include "group/Ios6GroupSctp.h"
#include "group/Ios6GroupStun.h"
#include "Ios6DiagnosticLog.h"
#include "Ios6DtlsCertificate.h"
#include "Ios6DtlsTransport.h"
#include "Ios6RelayConnection.h"
#include "Ios6TurnSocket.h"
#include "MediaTransport.h"
#include "media/VideoDecoder.h"
#include "media/VideoFrame.h"
#include "media/VideoReceiveStream.h"
#include "rtp/Rtcp.h"
#include "rtp/RtpTime.h"
#include "rtp/SrtpSession.h"
#include "rtp/TransportFeedbackGenerator.h"
#include "third-party/json11.hpp"

#include <arpa/inet.h>
#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdlib.h>
#include <string.h>
#include <syslog.h>
#include <unistd.h>

#include <algorithm>
#include <deque>
#include <map>

namespace tgcalls {
namespace group {

namespace {

const int64_t kFastCheckIntervalMicros = 100000;
const int kFastCheckCount = 10;
const int64_t kCheckIntervalMicros = 500000;
const int64_t kKeepaliveIntervalMicros = 2000000;
const int64_t kTransactionLifetimeMicros = 5000000;
const int64_t kConnectionTimeoutMicros = 6000000;
const int64_t kRejoinTimeoutMicros = 20000000;
const int64_t kTcpFallbackDelayMicros = 2500000;
const int64_t kLevelsIntervalMicros = 100000;
const int64_t kRtcpIntervalMicros = 1000000;
const int64_t kFeedbackIntervalMicros = 100000;
const int64_t kStatisticsIntervalMicros = 5000000;
const int64_t kVideoRetryMicros = 3000000;
const int64_t kDtlsTimerIntervalMicros = 100000;
const int64_t kMaxPollMicros = 100000;
const uint32_t kLocalPriority = (110U << 24) | (65535U << 8) | 255U;
const size_t kMaxReportBlocks = 8;
const size_t kDatagramCapacity = 2048;
const int kTracedPackets = 3;

class ScopedLock {
public:
    explicit ScopedLock(pthread_mutex_t *mutex) : _mutex(mutex) { pthread_mutex_lock(_mutex); }
    ~ScopedLock() { pthread_mutex_unlock(_mutex); }

private:
    ScopedLock(const ScopedLock &) = delete;
    ScopedLock &operator=(const ScopedLock &) = delete;

    pthread_mutex_t *_mutex;
};

std::string RandomIceString(size_t length) {
    static const char alphabet[] = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789+/";
    std::string result;
    for (size_t i = 0; i < length; ++i) {
        result.push_back(alphabet[arc4random_uniform(64)]);
    }
    return result;
}

uint32_t RandomNonZero() {
    uint32_t value = 0;
    while (value == 0) {
        value = arc4random();
    }
    return value;
}

std::string HexString(const uint8_t *data, size_t size) {
    static const char digits[] = "0123456789ABCDEF";
    std::string result;
    result.reserve(size * 2);
    for (size_t i = 0; i < size; ++i) {
        result.push_back(digits[data[i] >> 4]);
        result.push_back(digits[data[i] & 0x0F]);
    }
    return result;
}

std::string LowercaseString(const std::string &value) {
    std::string result = value;
    for (size_t i = 0; i < result.size(); ++i) {
        result[i] = (char)tolower((unsigned char)result[i]);
    }
    return result;
}

std::string JsonString(const json11::Json &object, const char *key) {
    const json11::Json &value = object[key];
    if (value.is_string()) {
        return value.string_value();
    }
    if (value.is_number()) {
        return std::to_string(value.int_value());
    }
    return std::string();
}

int VideoQualityHeight(GroupVideoQuality quality) {
    switch (quality) {
        case GroupVideoQualityThumbnail:
            return 180;
        case GroupVideoQualityMedium:
            return 360;
        case GroupVideoQualityFull:
            return 720;
        default:
            return 0;
    }
}

class TaskQueue {
public:
    TaskQueue() : _closed(false) {
        pthread_mutex_init(&_mutex, 0);
        _descriptors[0] = -1;
        _descriptors[1] = -1;
        if (pipe(_descriptors) == 0) {
            for (int i = 0; i < 2; ++i) {
                const int flags = fcntl(_descriptors[i], F_GETFL, 0);
                fcntl(_descriptors[i], F_SETFL, flags | O_NONBLOCK);
            }
        }
    }

    ~TaskQueue() {
        for (int i = 0; i < 2; ++i) {
            if (_descriptors[i] >= 0) {
                ::close(_descriptors[i]);
            }
        }
        pthread_mutex_destroy(&_mutex);
    }

    void post(const std::function<void()> &task) {
        ScopedLock lock(&_mutex);
        if (_closed) {
            return;
        }
        _tasks.push_back(task);
        const uint8_t byte = 1;
        if (_descriptors[1] >= 0) {
            ssize_t written = 0;
            do {
                written = write(_descriptors[1], &byte, 1);
            } while (written < 0 && errno == EINTR);
        }
    }

    void drain(std::deque<std::function<void()> > &tasks) {
        uint8_t buffer[64];
        if (_descriptors[0] >= 0) {
            while (read(_descriptors[0], buffer, sizeof(buffer)) > 0) {
            }
        }
        ScopedLock lock(&_mutex);
        tasks.swap(_tasks);
    }

    void close() {
        ScopedLock lock(&_mutex);
        _closed = true;
        const uint8_t byte = 1;
        if (_descriptors[1] >= 0) {
            ssize_t written = 0;
            do {
                written = write(_descriptors[1], &byte, 1);
            } while (written < 0 && errno == EINTR);
        }
    }

    bool isClosed() {
        ScopedLock lock(&_mutex);
        return _closed;
    }

    int readDescriptor() const { return _descriptors[0]; }

private:
    TaskQueue(const TaskQueue &) = delete;
    TaskQueue &operator=(const TaskQueue &) = delete;

    pthread_mutex_t _mutex;
    int _descriptors[2];
    bool _closed;
    std::deque<std::function<void()> > _tasks;
};

struct IceCandidate {
    std::string host;
    uint16_t port;
    uint32_t ipv4;
    bool tcp;
    uint32_t priority;
};

struct IcePath {
    IceCandidate candidate;
    std::shared_ptr<Ios6TurnSocket> socket;
    std::shared_ptr<Ios6RelayConnection> connection;
    std::vector<std::pair<StunTransactionId, int64_t> > transactions;
    int checksSent;
    int64_t nextCheckMicros;
    int64_t lastReceivedMicros;
    bool succeeded;
    bool failed;
    int sendFailures;

    IcePath() : checksSent(0), nextCheckMicros(0), lastReceivedMicros(0), succeeded(false), failed(false), sendFailures(0) {}
};

struct VideoChannel {
    std::string endpointId;
    uint32_t ssrc;
    uint32_t rtxSsrc;
    GroupVideoQuality minQuality;
    GroupVideoQuality maxQuality;
    std::map<uint32_t, uint32_t> layers;
    int64_t lastPacketMicros = 0;
    int lastMediaType = -1;
    unsigned int packets = 0;
    std::shared_ptr<VideoReceiveStream> stream;
};

}

class Ios6GroupInstanceInternal {
public:
    Ios6GroupInstanceInternal(const GroupInstanceConfiguration &configuration, const GroupInstanceCallbacks &callbacks);
    ~Ios6GroupInstanceInternal();

    void post(const std::function<void()> &task);
    void stop();

    void emitJoinPayload(std::function<void(uint32_t, const std::string &)> completion);
    void setJoinResponsePayload(const std::string &payload);
    void setConnectionMode(GroupConnectionMode mode, bool keepBroadcastIfWasEnabled);
    void setIsMuted(bool isMuted);
    void setVolume(uint32_t ssrc, double volume);
    void setRequestedVideoChannels(const std::vector<GroupVideoChannelRequest> &channels);
    void setVideoSink(const std::string &endpointId, const std::shared_ptr<VideoFrameSink> &sink);
    void handleBroadcastCurrentTime(int64_t timestampMilliseconds);
    void handleBroadcastPart(const GroupBroadcastPart &part);

    void handleRtp(rtp::MediaPacketRef &&packet);
    void handleRtcp(const rtp::MediaPacket &packet);
    void handleSenderReport(uint32_t ssrc, const rtp::RtcpSenderInfo &info, int64_t arrivalMicros);

private:
    class Receiver : public MediaTransport::Receiver {
    public:
        explicit Receiver(Ios6GroupInstanceInternal *owner) : _owner(owner) {}
        void onIncomingRtp(rtp::MediaPacketRef &&packet) override { _owner->handleRtp(std::move(packet)); }
        void onIncomingRtcp(rtp::MediaPacketRef &&packet) override { _owner->handleRtcp(*packet); }

    private:
        Ios6GroupInstanceInternal *_owner;
    };

    class RtcpRouter : public rtp::RtcpHandler {
    public:
        RtcpRouter(Ios6GroupInstanceInternal *owner, int64_t arrivalMicros) : _owner(owner), _arrivalMicros(arrivalMicros) {}
        void onSenderReport(uint32_t senderSsrc, const rtp::RtcpSenderInfo &info) override { _owner->handleSenderReport(senderSsrc, info, _arrivalMicros); }

    private:
        Ios6GroupInstanceInternal *_owner;
        int64_t _arrivalMicros;
    };

    static void *threadEntry(void *context);
    void run();
    void runTimers(int64_t nowMicros);
    int64_t nextDeadline(int64_t nowMicros);
    void shutdown();

    void resetRtc();
    void startRtc(int64_t nowMicros);
    void createPaths(int64_t nowMicros);
    void startTcpFallback(int64_t nowMicros);
    void connectCandidate(const IceCandidate &candidate, int64_t nowMicros);
    void addPath(const IceCandidate &candidate, const std::shared_ptr<Ios6TurnSocket> &socket, int64_t nowMicros);
    void readPath(const std::shared_ptr<IcePath> &path, int64_t nowMicros);
    void handleDatagram(const std::shared_ptr<IcePath> &path, const uint8_t *data, size_t size, int64_t nowMicros);
    void handleStun(const std::shared_ptr<IcePath> &path, const uint8_t *data, size_t size, int64_t nowMicros);
    void sendCheck(const std::shared_ptr<IcePath> &path, int64_t nowMicros);
    void selectPath(const std::shared_ptr<IcePath> &path);
    bool sendOnSelectedPath(const uint8_t *data, size_t size);
    void handleDtlsProgress(int64_t nowMicros);
    void setConnected(bool connected);
    void requestRejoin();
    void handlePathTimeout(int64_t nowMicros);
    void handleDtlsClosed(int64_t nowMicros);
    void logStatistics();
    void sendRtcpReport(int64_t nowMicros);
    void sendTransportFeedback();

    void selectVideoLayer(VideoChannel &channel, uint32_t source);
    void indexVideoStreams();
    void applyVideoChannels();
    void sendVideoConstraints();
    void parseVideoInformation(const json11::Json &video);

    GroupInstanceConfiguration _configuration;
    GroupInstanceCallbacks _callbacks;
    std::shared_ptr<TaskQueue> _queue;
    pthread_t _thread;
    bool _threadStarted;

    std::shared_ptr<MediaTransport> _mediaTransport;
    std::shared_ptr<Receiver> _receiver;
    std::shared_ptr<Ios6GroupAudio> _audio;
    std::unique_ptr<Ios6GroupBroadcast> _broadcast;

    GroupConnectionMode _mode;
    bool _keepBroadcastUntilConnected;
    bool _muted;
    bool _connected;
    bool _broadcastConnected;
    bool _rejoinRequested;

    std::string _localUfrag;
    std::string _localPassword;
    uint64_t _tieBreaker;
    bool _controlling;
    uint32_t _localSsrc;
    std::unique_ptr<Ios6DtlsCertificate> _certificate;

    bool _hasRemoteParameters;
    std::string _remoteUfrag;
    std::string _remotePassword;
    std::string _remoteFingerprint;
    std::string _remoteSetup;
    std::vector<IceCandidate> _remoteCandidates;
    std::vector<std::shared_ptr<IcePath> > _paths;
    std::shared_ptr<IcePath> _selectedPath;
    bool _rtcStarted;
    bool _tcpFallbackStarted;
    int64_t _checksStartedMicros;
    int64_t _lastReceivedMicros;
    int64_t _disconnectedSinceMicros;

    std::unique_ptr<Ios6DtlsTransport> _dtls;
    bool _dtlsStarted;
    bool _dtlsReady;
    int64_t _nextDtlsTimerMicros;
    std::shared_ptr<rtp::SrtpSession> _srtp;
    std::unique_ptr<Ios6GroupSctp> _sctp;
    int64_t _nextVideoRetryMicros = 0;
    unsigned int _videoRetries = 0;
    bool _sentConstraints = false;
    bool _dataChannelOpen;

    rtp::RtpExtensionMap _audioExtensions;
    rtp::RtpExtensionMap _videoExtensions;
    std::vector<NegotiatedPayloadType> _videoPayloadTypes;
    std::vector<GroupVideoChannelRequest> _requestedVideoChannels;
    std::map<std::string, VideoChannel> _videoChannels;
    std::map<uint32_t, std::shared_ptr<VideoReceiveStream> > _videoStreamsBySsrc;
    std::map<std::string, std::shared_ptr<VideoSinkHub> > _videoSinks;

    rtp::TransportFeedbackGenerator _feedback;
    uint32_t _lastMediaSsrc;
    int64_t _nextLevelsMicros;
    int64_t _nextRtcpMicros;
    int64_t _nextFeedbackMicros;
    int64_t _nextStatisticsMicros;
    uint32_t _receivedRtpPackets;
    int64_t _dtlsReadyMicros;
    int _tracedSctpPackets;
    int _tracedRtcpPackets;
    int _tracedSctpInPackets;
};

Ios6GroupInstanceInternal::Ios6GroupInstanceInternal(const GroupInstanceConfiguration &configuration, const GroupInstanceCallbacks &callbacks) :
_configuration(configuration),
_callbacks(callbacks),
_queue(new TaskQueue()),
_threadStarted(false),
_mode(GroupConnectionModeNone),
_keepBroadcastUntilConnected(false),
_muted(true),
_connected(false),
_broadcastConnected(false),
_rejoinRequested(false),
_tieBreaker(0),
_controlling(false),
_localSsrc(0),
_hasRemoteParameters(false),
_rtcStarted(false),
_tcpFallbackStarted(false),
_checksStartedMicros(0),
_lastReceivedMicros(0),
_disconnectedSinceMicros(0),
_dtlsStarted(false),
_dtlsReady(false),
_nextDtlsTimerMicros(0),
_dataChannelOpen(false),
_lastMediaSsrc(0),
_nextLevelsMicros(0),
_nextRtcpMicros(0),
_nextFeedbackMicros(0),
_nextStatisticsMicros(0),
_receivedRtpPackets(0),
_dtlsReadyMicros(0),
_tracedSctpPackets(0),
_tracedRtcpPackets(0),
_tracedSctpInPackets(0) {
    _audioExtensions.registerExtension(rtp::RtpExtensionAudioLevel, 1);
    _audioExtensions.registerExtension(rtp::RtpExtensionAbsSendTime, 2);
    _audioExtensions.registerExtension(rtp::RtpExtensionTransportSequenceNumber, 3);
    _mediaTransport.reset(new MediaTransport());
    _receiver.reset(new Receiver(this));
    _mediaTransport->setReceiver(_receiver);
    _audio.reset(new Ios6GroupAudio(_configuration.audio, _mediaTransport));
    GroupInstanceCallbacks callbackCopy = _callbacks;
    _broadcast.reset(new Ios6GroupBroadcast(_audio, [callbackCopy](int64_t timestamp, int64_t duration) {
        if (callbackCopy.requestBroadcastPart) {
            callbackCopy.requestBroadcastPart(timestamp, duration);
        }
    }, [callbackCopy]() {
        if (callbackCopy.requestCurrentTime) {
            callbackCopy.requestCurrentTime();
        }
    }, [this]() {
        requestRejoin();
    }));
    _threadStarted = pthread_create(&_thread, 0, &Ios6GroupInstanceInternal::threadEntry, this) == 0;
}

Ios6GroupInstanceInternal::~Ios6GroupInstanceInternal() {
    stop();
}

void Ios6GroupInstanceInternal::post(const std::function<void()> &task) {
    _queue->post(task);
}

void Ios6GroupInstanceInternal::stop() {
    if (!_threadStarted) {
        return;
    }
    _queue->close();
    if (!pthread_equal(pthread_self(), _thread)) {
        pthread_join(_thread, 0);
    }
    _threadStarted = false;
}

void *Ios6GroupInstanceInternal::threadEntry(void *context) {
    static_cast<Ios6GroupInstanceInternal *>(context)->run();
    return 0;
}

void Ios6GroupInstanceInternal::run() {
    std::deque<std::function<void()> > tasks;
    std::vector<struct pollfd> descriptors;
    std::vector<std::shared_ptr<IcePath> > polledPaths;
    for (;;) {
        _queue->drain(tasks);
        while (!tasks.empty()) {
            std::function<void()> task = tasks.front();
            tasks.pop_front();
            task();
        }
        if (_queue->isClosed()) {
            break;
        }
        int64_t now = rtp::MonotonicMicros();
        runTimers(now);
        const int64_t deadline = nextDeadline(now);
        int timeoutMs = (int)((deadline - now + 999) / 1000);
        if (timeoutMs < 0) {
            timeoutMs = 0;
        }
        descriptors.clear();
        polledPaths.clear();
        struct pollfd wake;
        wake.fd = _queue->readDescriptor();
        wake.events = POLLIN;
        wake.revents = 0;
        descriptors.push_back(wake);
        for (size_t i = 0; i < _paths.size(); ++i) {
            if (_paths[i]->failed || !_paths[i]->socket) {
                continue;
            }
            struct pollfd item;
            item.fd = _paths[i]->socket->descriptor();
            item.events = POLLIN;
            item.revents = 0;
            descriptors.push_back(item);
            polledPaths.push_back(_paths[i]);
        }
        const int ready = poll(&descriptors[0], (nfds_t)descriptors.size(), timeoutMs);
        if (ready <= 0) {
            continue;
        }
        now = rtp::MonotonicMicros();
        for (size_t i = 1; i < descriptors.size(); ++i) {
            if ((descriptors[i].revents & (POLLIN | POLLERR | POLLHUP)) != 0) {
                readPath(polledPaths[i - 1], now);
            }
        }
    }
    shutdown();
}

void Ios6GroupInstanceInternal::shutdown() {
    _broadcast->stop();
    resetRtc();
    _mediaTransport->setReceiver(std::shared_ptr<MediaTransport::Receiver>());
    _mediaTransport->shutdown();
    _videoChannels.clear();
    _videoStreamsBySsrc.clear();
    _videoSinks.clear();
}

int64_t Ios6GroupInstanceInternal::nextDeadline(int64_t nowMicros) {
    int64_t deadline = nowMicros + kMaxPollMicros;
    if (_nextLevelsMicros != 0 && _nextLevelsMicros < deadline) {
        deadline = _nextLevelsMicros;
    }
    for (size_t i = 0; i < _paths.size(); ++i) {
        if (!_paths[i]->failed && _paths[i]->nextCheckMicros != 0 && _paths[i]->nextCheckMicros < deadline) {
            deadline = _paths[i]->nextCheckMicros;
        }
    }
    if (_dtlsStarted && !_dtlsReady && _nextDtlsTimerMicros < deadline) {
        deadline = _nextDtlsTimerMicros;
    }
    if (_sctp) {
        const int64_t sctpDeadline = _sctp->nextTimeoutMicros();
        if (sctpDeadline != 0 && sctpDeadline < deadline) {
            deadline = sctpDeadline;
        }
    }
    const int64_t broadcastDeadline = _broadcast->nextTimeoutMicros();
    if (broadcastDeadline != 0 && broadcastDeadline < deadline) {
        deadline = broadcastDeadline;
    }
    if (_connected && _nextFeedbackMicros < deadline) {
        deadline = _nextFeedbackMicros;
    }
    return deadline;
}

void Ios6GroupInstanceInternal::runTimers(int64_t nowMicros) {
    if (_mode != GroupConnectionModeNone && nowMicros >= _nextLevelsMicros) {
        _nextLevelsMicros = nowMicros + kLevelsIntervalMicros;
        std::vector<GroupAudioLevel> levels;
        _audio->collectLevels(levels, nowMicros);
        if (_callbacks.audioLevelsUpdated) {
            _callbacks.audioLevelsUpdated(levels);
        }
    }
    _broadcast->tick(nowMicros);
    if (!_rtcStarted) {
        return;
    }
    for (size_t i = 0; i < _paths.size(); ++i) {
        const std::shared_ptr<IcePath> &path = _paths[i];
        if (path->failed) {
            continue;
        }
        std::vector<std::pair<StunTransactionId, int64_t> >::iterator transaction = path->transactions.begin();
        while (transaction != path->transactions.end()) {
            if (nowMicros - transaction->second > kTransactionLifetimeMicros) {
                transaction = path->transactions.erase(transaction);
            } else {
                ++transaction;
            }
        }
        if (nowMicros >= path->nextCheckMicros) {
            sendCheck(path, nowMicros);
        }
    }
    if (_dtlsStarted && !_dtlsReady && nowMicros >= _nextDtlsTimerMicros) {
        _nextDtlsTimerMicros = nowMicros + kDtlsTimerIntervalMicros;
        _dtls->handleTimeout();
        handleDtlsProgress(nowMicros);
    }
    if (_sctp) {
        _sctp->tick(nowMicros);
        if (!_sctp->canSend()) _sentConstraints = false;
        if (!_videoChannels.empty()) {
            if (_sctp->canSend() && !_sentConstraints) sendVideoConstraints();
            if (_videoRetries < 3 && nowMicros >= _nextVideoRetryMicros) {
                ++_videoRetries;
                _nextVideoRetryMicros = nowMicros + kVideoRetryMicros;
                if (!_sctp->canSend() && _tracedSctpInPackets == 0 && _videoRetries == 2) {
                    _sctp->start(nowMicros, 0);
                } else if (_sctp->canSend()) {
                    bool stalled = false;
                    for (auto &entry : _videoChannels) {
                        if (entry.second.stream->statistics().framesDecoded == 0) {
                            entry.second.stream->requestKeyframe();
                            stalled = true;
                        }
                    }
                    if (stalled) sendVideoConstraints();
                }
            }
        }
    }
    if (_connected) {
        if (nowMicros >= _nextRtcpMicros) {
            _nextRtcpMicros = nowMicros + kRtcpIntervalMicros;
            sendRtcpReport(nowMicros);
        }
        if (nowMicros >= _nextFeedbackMicros) {
            _nextFeedbackMicros = nowMicros + kFeedbackIntervalMicros;
            sendTransportFeedback();
        }
        if (nowMicros - _lastReceivedMicros > kConnectionTimeoutMicros) {
            handlePathTimeout(nowMicros);
        }
    } else if (!_tcpFallbackStarted && !_selectedPath && nowMicros - _checksStartedMicros > kTcpFallbackDelayMicros) {
        startTcpFallback(nowMicros);
    }
    if (!_connected && _disconnectedSinceMicros != 0 && nowMicros - _disconnectedSinceMicros > kRejoinTimeoutMicros) {
        requestRejoin();
    }
    if (nowMicros >= _nextStatisticsMicros) {
        _nextStatisticsMicros = nowMicros + kStatisticsIntervalMicros;
        logStatistics();
    }
}

void Ios6GroupInstanceInternal::resetRtc() {
    if (_sctp) {
        _sctp->stop();
        _sctp.reset();
    }
    _dataChannelOpen = false;
    _mediaTransport->clearPath();
    _audio->setSendingEnabled(false);
    _selectedPath.reset();
    for (size_t i = 0; i < _paths.size(); ++i) {
        if (_paths[i]->socket) {
            _paths[i]->socket->stop();
        }
    }
    _paths.clear();
    _dtls.reset();
    _dtlsStarted = false;
    _dtlsReady = false;
    _srtp.reset();
    _rtcStarted = false;
    _tcpFallbackStarted = false;
    _checksStartedMicros = 0;
    _lastReceivedMicros = 0;
    _disconnectedSinceMicros = 0;
    _controlling = false;
    for (std::map<std::string, VideoChannel>::iterator it = _videoChannels.begin(); it != _videoChannels.end(); ++it) {
        it->second.stream.reset();
    }
    _videoChannels.clear();
    _videoStreamsBySsrc.clear();
    if (_connected) {
        setConnected(false);
    }
}

void Ios6GroupInstanceInternal::emitJoinPayload(std::function<void(uint32_t, const std::string &)> completion) {
    resetRtc();
    _hasRemoteParameters = false;
    _rejoinRequested = false;
    _localUfrag = RandomIceString(4);
    _localPassword = RandomIceString(24);
    _tieBreaker = ((uint64_t)arc4random() << 32) | arc4random();
    _localSsrc = RandomNonZero();
    _certificate.reset(new Ios6DtlsCertificate());
    if (!_certificate->generate()) {
        _certificate.reset();
    }
    _audio->setOutgoing(_localSsrc, _audioExtensions);

    json11::Json::object fingerprint;
    fingerprint.insert(std::make_pair("hash", json11::Json("sha-256")));
    fingerprint.insert(std::make_pair("setup", json11::Json("passive")));
    fingerprint.insert(std::make_pair("fingerprint", json11::Json(_certificate ? _certificate->fingerprint() : std::string())));
    json11::Json::array fingerprints;
    fingerprints.push_back(json11::Json(fingerprint));
    json11::Json::object object;
    object.insert(std::make_pair("ufrag", json11::Json(_localUfrag)));
    object.insert(std::make_pair("pwd", json11::Json(_localPassword)));
    object.insert(std::make_pair("fingerprints", json11::Json(fingerprints)));
    object.insert(std::make_pair("ssrc", json11::Json((int)(int32_t)_localSsrc)));
#if !defined(ONEGRAM_ARMV6)
    object.insert(std::make_pair("ssrc-groups", json11::Json(json11::Json::array())));
#endif
    const std::string payload = json11::Json(object).dump();
    if (completion) {
        completion(_localSsrc, payload);
    }
}

void Ios6GroupInstanceInternal::setJoinResponsePayload(const std::string &payload) {
    std::string error;
    const json11::Json json = json11::Json::parse(payload, error);
    const json11::Json &transport = json["transport"];
    if (!transport.is_object()) {
        return;
    }
    resetRtc();
    _remoteUfrag = JsonString(transport, "ufrag");
    _remotePassword = JsonString(transport, "pwd");
    _remoteFingerprint.clear();
    _remoteSetup.clear();
    const json11::Json::array &fingerprints = transport["fingerprints"].array_items();
    for (size_t i = 0; i < fingerprints.size(); ++i) {
        if (LowercaseString(JsonString(fingerprints[i], "hash")) == "sha-256") {
            _remoteFingerprint = JsonString(fingerprints[i], "fingerprint");
            _remoteSetup = JsonString(fingerprints[i], "setup");
            break;
        }
    }
    _remoteCandidates.clear();
    const json11::Json::array &candidates = transport["candidates"].array_items();
    for (size_t i = 0; i < candidates.size(); ++i) {
        const json11::Json &item = candidates[i];
        const std::string component = JsonString(item, "component");
        if (!component.empty() && component != "1") {
            continue;
        }
        IceCandidate candidate;
        candidate.host = JsonString(item, "ip");
        candidate.port = (uint16_t)atoi(JsonString(item, "port").c_str());
        candidate.priority = (uint32_t)strtoul(JsonString(item, "priority").c_str(), 0, 10);
        const std::string protocol = LowercaseString(JsonString(item, "protocol"));
        const std::string tcpType = LowercaseString(JsonString(item, "tcptype"));
        candidate.tcp = protocol == "tcp";
        struct in_addr address;
        if (candidate.port == 0 || inet_pton(AF_INET, candidate.host.c_str(), &address) != 1) {
            continue;
        }
        if (candidate.tcp && !tcpType.empty() && tcpType != "passive") {
            continue;
        }
        if (!candidate.tcp && protocol != "udp") {
            continue;
        }
        candidate.ipv4 = ntohl(address.s_addr);
        _remoteCandidates.push_back(candidate);
    }
    _hasRemoteParameters = !_remoteUfrag.empty() && !_remotePassword.empty() && !_remoteFingerprint.empty() && !_remoteCandidates.empty() && _certificate;
    parseVideoInformation(json["video"]);
    if (_hasRemoteParameters && _mode == GroupConnectionModeRtc) {
        startRtc(rtp::MonotonicMicros());
    }
}

void Ios6GroupInstanceInternal::parseVideoInformation(const json11::Json &video) {
    _videoPayloadTypes.clear();
    _videoExtensions.clear();
    if (!video.is_object()) {
        return;
    }
    const std::vector<VideoCodecSupport> supported = SupportedVideoDecoders();
    const json11::Json::array &payloadTypes = video["payload-types"].array_items();
    std::vector<std::pair<uint8_t, uint8_t> > rtxMapping;
    for (size_t i = 0; i < payloadTypes.size(); ++i) {
        const json11::Json &item = payloadTypes[i];
        if (!item["id"].is_number()) {
            continue;
        }
        const uint8_t id = (uint8_t)item["id"].int_value();
        const std::string name = JsonString(item, "name");
        const std::string lowercaseName = LowercaseString(name);
        if (lowercaseName == "rtx") {
            const json11::Json &apt = item["parameters"]["apt"];
            if (apt.is_string()) {
                rtxMapping.push_back(std::make_pair((uint8_t)atoi(apt.string_value().c_str()), id));
            } else if (apt.is_number()) {
                rtxMapping.push_back(std::make_pair((uint8_t)apt.int_value(), id));
            }
            continue;
        }
        bool isSupported = lowercaseName == "vp9";
        for (size_t j = 0; j < supported.size(); ++j) {
            if (LowercaseString(supported[j].name) == lowercaseName) {
                isSupported = true;
                break;
            }
        }
        syslog(LOG_NOTICE, "IOS6WEBRTC group.video.payload pt=%u codec=%.16s supported=%d",
            (unsigned int)id, lowercaseName.c_str(), isSupported ? 1 : 0);
        if (!isSupported) {
            continue;
        }
        NegotiatedPayloadType payloadType;
        payloadType.id = id;
        payloadType.name = name;
        payloadType.clockrate = item["clockrate"].is_number() ? (uint32_t)item["clockrate"].int_value() : 90000;
        payloadType.channels = 0;
        const json11::Json::array &feedback = item["rtcp-fbs"].array_items();
        for (size_t j = 0; j < feedback.size(); ++j) {
            const std::string type = LowercaseString(JsonString(feedback[j], "type"));
            const std::string subtype = LowercaseString(JsonString(feedback[j], "subtype"));
            if (type == "nack" && subtype.empty()) {
                payloadType.nack = true;
            } else if ((type == "nack" && subtype == "pli") || type == "nack pli") {
                payloadType.pictureLossIndication = true;
            } else if ((type == "ccm" && subtype == "fir") || type == "ccm fir") {
                payloadType.fullIntraRequest = true;
            } else if (type == "goog-remb") {
                payloadType.receiverEstimatedMaxBitrate = true;
            } else if (type == "transport-cc") {
                payloadType.transportFeedback = true;
            }
        }
        const json11::Json::object &parameters = item["parameters"].object_items();
        for (json11::Json::object::const_iterator it = parameters.begin(); it != parameters.end(); ++it) {
            if (it->second.is_string()) {
                payloadType.parameters.push_back(std::make_pair(it->first, it->second.string_value()));
            } else if (it->second.is_number()) {
                payloadType.parameters.push_back(std::make_pair(it->first, std::to_string(it->second.int_value())));
            }
        }
        _videoPayloadTypes.push_back(payloadType);
    }
    for (size_t i = 0; i < rtxMapping.size(); ++i) {
        for (size_t j = 0; j < _videoPayloadTypes.size(); ++j) {
            if (_videoPayloadTypes[j].id == rtxMapping[i].first) {
                _videoPayloadTypes[j].hasRtx = true;
                _videoPayloadTypes[j].rtxId = rtxMapping[i].second;
            }
        }
    }
    const json11::Json::array &extensions = video["rtp-hdrexts"].array_items();
    for (size_t i = 0; i < extensions.size(); ++i) {
        if (extensions[i]["id"].is_number() && extensions[i]["uri"].is_string()) {
            _videoExtensions.registerUri(extensions[i]["uri"].string_value(), extensions[i]["id"].int_value());
        }
    }
}

void Ios6GroupInstanceInternal::startRtc(int64_t nowMicros) {
    if (_rtcStarted || !_hasRemoteParameters) {
        return;
    }
    _rtcStarted = true;
    _rejoinRequested = false;
    _disconnectedSinceMicros = nowMicros;
    _receivedRtpPackets = 0;
    _nextStatisticsMicros = nowMicros + kStatisticsIntervalMicros;
    _dtls.reset(new Ios6DtlsTransport([this](const uint8_t *data, size_t size) {
        return sendOnSelectedPath(data, size);
    }));
    _dtls->setAllowsAeadAes128Gcm(_configuration.allowAeadAes128Gcm);
    _dtls->setAllowsAes128CmSha1_80(!_configuration.allowAeadAes128Gcm);
    _dtls->setExtendedMasterSecret(true);
    _dtls->setApplicationDataCallback([this](const uint8_t *data, size_t size) {
        if (++_tracedSctpInPackets <= kTracedPackets) {
            syslog(LOG_NOTICE, "IOS6WEBRTC group.sctp.in sinceReadyMs=%lld bytes=%lu chunk=%d", (long long)((rtp::MonotonicMicros() - _dtlsReadyMicros) / 1000), (unsigned long)size, size > 12 ? (int)data[12] : -1);
        }
        if (_sctp) {
            _sctp->receivePacket(data, size, rtp::MonotonicMicros());
        }
    });
    if (!_dtls->configure(_certificate->certificate(), _certificate->privateKey(), "sha-256", _remoteFingerprint, _remoteSetup.empty() ? std::string("active") : _remoteSetup, false)) {
        _dtls.reset();
        _rtcStarted = false;
        requestRejoin();
        return;
    }
    _audio->start(true);
    _audio->setMuted(_muted);
    createPaths(nowMicros);
    applyVideoChannels();
}

void Ios6GroupInstanceInternal::createPaths(int64_t nowMicros) {
    for (size_t i = 0; i < _paths.size(); ++i) {
        if (_paths[i]->socket) {
            _paths[i]->socket->stop();
        }
    }
    _paths.clear();
    _tcpFallbackStarted = false;
    _checksStartedMicros = nowMicros;
    size_t connecting = 0;
    for (size_t i = 0; i < _remoteCandidates.size(); ++i) {
        const IceCandidate &candidate = _remoteCandidates[i];
        if (candidate.tcp) {
            continue;
        }
        if (_configuration.proxy) {
            connectCandidate(candidate, nowMicros);
            ++connecting;
            continue;
        }
        std::string error;
        std::shared_ptr<Ios6TurnSocket> socket = Ios6TurnSocket::connect(candidate.host, candidate.port, false, &error);
        if (!socket) {
            continue;
        }
        std::shared_ptr<IcePath> path(new IcePath());
        path->candidate = candidate;
        path->socket = socket;
        path->connection = Ios6RelayConnection::direct(socket);
        path->nextCheckMicros = nowMicros;
        _paths.push_back(path);
    }
    if (_paths.empty() && connecting == 0) {
        startTcpFallback(nowMicros);
    }
}

void Ios6GroupInstanceInternal::startTcpFallback(int64_t nowMicros) {
    if (_tcpFallbackStarted) {
        return;
    }
    _tcpFallbackStarted = true;
    for (size_t i = 0; i < _remoteCandidates.size(); ++i) {
        if (_remoteCandidates[i].tcp) {
            connectCandidate(_remoteCandidates[i], nowMicros);
        }
    }
}

void Ios6GroupInstanceInternal::connectCandidate(const IceCandidate &candidate, int64_t nowMicros) {
    struct ConnectTask {
        std::shared_ptr<TaskQueue> queue;
        Ios6GroupInstanceInternal *owner;
        IceCandidate candidate;
        std::shared_ptr<Proxy> proxy;
        int64_t startedMicros;
    };
    ConnectTask *task = new ConnectTask();
    task->queue = _queue;
    task->owner = this;
    task->candidate = candidate;
    task->proxy = _configuration.proxy;
    task->startedMicros = nowMicros;
    pthread_t thread;
    pthread_attr_t attributes;
    pthread_attr_init(&attributes);
    pthread_attr_setdetachstate(&attributes, PTHREAD_CREATE_DETACHED);
    const int created = pthread_create(&thread, &attributes, [](void *context) -> void * {
        ConnectTask *task = static_cast<ConnectTask *>(context);
        std::string error;
        const Ios6TurnSocket::Framing framing = task->candidate.tcp ? Ios6TurnSocket::FramingRfc4571 : Ios6TurnSocket::FramingStun;
        std::shared_ptr<Ios6TurnSocket> socket = Ios6TurnSocket::connect(task->candidate.host, task->candidate.port, task->candidate.tcp, &error, framing, task->proxy.get());
        if (socket) {
            Ios6GroupInstanceInternal *owner = task->owner;
            IceCandidate candidate = task->candidate;
            int64_t startedMicros = task->startedMicros;
            task->queue->post([owner, candidate, socket, startedMicros]() {
                owner->addPath(candidate, socket, startedMicros);
            });
        } else {
            syslog(LOG_NOTICE, "IOS6WEBRTC group.path.connect.fail host=%s port=%u tcp=%d proxy=%d error=%s", task->candidate.host.c_str(), (unsigned int)task->candidate.port, task->candidate.tcp ? 1 : 0, task->proxy ? 1 : 0, error.c_str());
        }
        delete task;
        return 0;
    }, task);
    pthread_attr_destroy(&attributes);
    if (created != 0) {
        delete task;
    }
}

void Ios6GroupInstanceInternal::addPath(const IceCandidate &candidate, const std::shared_ptr<Ios6TurnSocket> &socket, int64_t startedMicros) {
    if (!_rtcStarted || startedMicros != _checksStartedMicros || _selectedPath) {
        socket->stop();
        return;
    }
    std::shared_ptr<IcePath> path(new IcePath());
    path->candidate = candidate;
    path->socket = socket;
    path->connection = Ios6RelayConnection::direct(socket);
    path->nextCheckMicros = rtp::MonotonicMicros();
    _paths.push_back(path);
}

void Ios6GroupInstanceInternal::readPath(const std::shared_ptr<IcePath> &path, int64_t nowMicros) {
    uint8_t buffer[kDatagramCapacity];
    for (int iteration = 0; iteration < 64; ++iteration) {
        if (path->failed || !path->socket) {
            return;
        }
        const ssize_t received = path->socket->receivePacket(buffer, sizeof(buffer), 0);
        if (received > 0) {
            handleDatagram(path, buffer, (size_t)received, nowMicros);
            continue;
        }
        if (received < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR)) {
            return;
        }
        if (received < 0 && path->candidate.tcp == false && errno == ECONNREFUSED) {
            return;
        }
        path->failed = true;
        if (_selectedPath == path) {
            _selectedPath.reset();
            _mediaTransport->clearPath();
        }
        return;
    }
}

void Ios6GroupInstanceInternal::handleDatagram(const std::shared_ptr<IcePath> &path, const uint8_t *data, size_t size, int64_t nowMicros) {
    if (size == 0) {
        return;
    }
    path->lastReceivedMicros = nowMicros;
    if (LooksLikeStun(data, size)) {
        handleStun(path, data, size, nowMicros);
        return;
    }
    if (path != _selectedPath) {
        return;
    }
    _lastReceivedMicros = nowMicros;
    if (data[0] >= 20 && data[0] <= 63) {
        if (_dtls) {
            _dtls->receiveDatagram(data, size);
            handleDtlsProgress(nowMicros);
            if (_dtls && _dtls->isClosed()) {
                handleDtlsClosed(nowMicros);
            }
        }
    } else if (data[0] >= 128 && data[0] <= 191) {
        _mediaTransport->handleIncomingDatagram(data, size, nowMicros);
    }
}

void Ios6GroupInstanceInternal::handleStun(const std::shared_ptr<IcePath> &path, const uint8_t *data, size_t size, int64_t nowMicros) {
    StunMessage message;
    if (!ParseStunMessage(data, size, &message)) {
        return;
    }
    if (message.type == kStunBindingRequest) {
        const std::string prefix = _localUfrag + ":";
        if (!message.hasUsername || message.username.compare(0, prefix.size(), prefix) != 0 || !VerifyStunMessageIntegrity(data, size, message, _localPassword)) {
            return;
        }
        if (message.controlling && _controlling) {
            if (_tieBreaker >= message.tieBreaker) {
                std::vector<uint8_t> response = BuildStunRoleConflictError(message.transactionId, _localPassword);
                path->socket->sendPacket(&response[0], response.size());
                return;
            }
            _controlling = false;
        } else if (message.controlled && !_controlling) {
            if (_tieBreaker >= message.tieBreaker) {
                _controlling = true;
            } else {
                std::vector<uint8_t> response = BuildStunRoleConflictError(message.transactionId, _localPassword);
                path->socket->sendPacket(&response[0], response.size());
                return;
            }
        }
        std::vector<uint8_t> response = BuildStunBindingSuccess(message.transactionId, path->candidate.ipv4, path->candidate.port, _localPassword);
        path->socket->sendPacket(&response[0], response.size());
        if (path == _selectedPath) {
            _lastReceivedMicros = nowMicros;
        }
        if (path->succeeded && (message.useCandidate || !_selectedPath)) {
            selectPath(path);
        } else if (!path->succeeded) {
            path->nextCheckMicros = nowMicros;
        }
        return;
    }
    if (message.type != kStunBindingSuccess && message.type != kStunBindingError) {
        return;
    }
    bool known = false;
    for (size_t i = 0; i < path->transactions.size(); ++i) {
        if (path->transactions[i].first == message.transactionId) {
            path->transactions.erase(path->transactions.begin() + i);
            known = true;
            break;
        }
    }
    if (!known || !VerifyStunMessageIntegrity(data, size, message, _remotePassword)) {
        return;
    }
    if (message.type == kStunBindingError) {
        if (message.errorCode == 487) {
            _controlling = !_controlling;
            path->nextCheckMicros = nowMicros;
        }
        return;
    }
    path->succeeded = true;
    if (path == _selectedPath) {
        _lastReceivedMicros = nowMicros;
    }
    if (!_selectedPath || (_selectedPath->candidate.tcp && !path->candidate.tcp) || _selectedPath->failed) {
        selectPath(path);
    }
}

void Ios6GroupInstanceInternal::sendCheck(const std::shared_ptr<IcePath> &path, int64_t nowMicros) {
    const StunTransactionId transactionId = StunTransactionId::random();
    const std::vector<uint8_t> request = BuildStunBindingRequest(transactionId, _remoteUfrag + ":" + _localUfrag, _remotePassword, kLocalPriority, _controlling, _tieBreaker, _controlling);
    const ssize_t sent = path->socket->sendPacket(&request[0], request.size());
    if (sent == (ssize_t)request.size()) {
        path->transactions.push_back(std::make_pair(transactionId, nowMicros));
        path->sendFailures = 0;
    } else if (++path->sendFailures > 20) {
        path->failed = true;
        if (_selectedPath == path) {
            _selectedPath.reset();
            _mediaTransport->clearPath();
        }
    }
    ++path->checksSent;
    int64_t interval = kCheckIntervalMicros;
    if (path == _selectedPath) {
        interval = kKeepaliveIntervalMicros;
    } else if (path->checksSent < kFastCheckCount) {
        interval = kFastCheckIntervalMicros;
    }
    path->nextCheckMicros = nowMicros + interval;
}

void Ios6GroupInstanceInternal::selectPath(const std::shared_ptr<IcePath> &path) {
    if (_selectedPath == path) {
        return;
    }
    _selectedPath = path;
    _lastReceivedMicros = rtp::MonotonicMicros();
    for (size_t i = 0; i < _paths.size(); ++i) {
        if (_paths[i] != path && !_paths[i]->succeeded) {
            _paths[i]->nextCheckMicros = _lastReceivedMicros + kKeepaliveIntervalMicros;
        }
    }
    if (_dtls && !_dtlsStarted) {
        _dtlsStarted = true;
        _nextDtlsTimerMicros = _lastReceivedMicros + kDtlsTimerIntervalMicros;
        _dtls->start();
        handleDtlsProgress(_lastReceivedMicros);
    }
    if (_srtp) {
        _mediaTransport->setPath(path->connection, std::string(), 0, _srtp);
        setConnected(true);
    }
}

bool Ios6GroupInstanceInternal::sendOnSelectedPath(const uint8_t *data, size_t size) {
    if (!_selectedPath || !_selectedPath->socket) {
        return false;
    }
    return _selectedPath->socket->sendPacket(data, size) == (ssize_t)size;
}

void Ios6GroupInstanceInternal::handleDtlsProgress(int64_t nowMicros) {
    if (!_dtls || _dtlsReady) {
        return;
    }
    if (_dtls->isFailed()) {
        requestRejoin();
        return;
    }
    if (!_dtls->isReady()) {
        return;
    }
    _dtlsReady = true;
    _dtlsReadyMicros = nowMicros;
    _tracedSctpPackets = 0;
    _tracedRtcpPackets = 0;
    _tracedSctpInPackets = 0;
    syslog(LOG_NOTICE, "IOS6WEBRTC group.dtls.ready profile=%d", (int)_dtls->srtpProfile());
    _srtp = rtp::SrtpSession::createFromDtlsKeyingMaterial(_dtls->srtpKeyMaterial(), _dtls->isClient(), _dtls->srtpProfile() == Ios6DtlsTransport::SrtpProfileAeadAes128Gcm);
    if (!_srtp) {
        requestRejoin();
        return;
    }
    if (_selectedPath) {
        _mediaTransport->setPath(_selectedPath->connection, std::string(), 0, _srtp);
    }
    _sctp.reset(new Ios6GroupSctp([this](const uint8_t *data, size_t size) {
        if (++_tracedSctpPackets <= kTracedPackets) {
            syslog(LOG_NOTICE, "IOS6WEBRTC group.sctp.out sinceReadyMs=%lld bytes=%lu chunk=%d", (long long)((rtp::MonotonicMicros() - _dtlsReadyMicros) / 1000), (unsigned long)size, size > 12 ? (int)data[12] : -1);
        }
        if (_dtls && !_dtls->sendApplicationData(data, size)) {
            syslog(LOG_NOTICE, "IOS6WEBRTC group.sctp.write.failed bytes=%lu", (unsigned long)size);
        }
    }, [](const std::string &) {
    }, [this](bool isOpen) {
        _dataChannelOpen = isOpen;
        _sentConstraints = false;
        if (isOpen) {
            sendVideoConstraints();
        }
    }));
    _sentConstraints = false;
    _videoRetries = 0;
    _nextVideoRetryMicros = nowMicros + kVideoRetryMicros;
    _sctp->start(nowMicros, 0);
    setConnected(true);
}

void Ios6GroupInstanceInternal::setConnected(bool connected) {
    if (_connected == connected) {
        return;
    }
    _connected = connected;
    if (connected) {
        _disconnectedSinceMicros = 0;
        _rejoinRequested = false;
        _audio->setSendingEnabled(true);
        _nextRtcpMicros = rtp::MonotonicMicros() + kRtcpIntervalMicros;
        _nextFeedbackMicros = 0;
        if (_keepBroadcastUntilConnected) {
            _keepBroadcastUntilConnected = false;
            _broadcast->stop();
            _broadcastConnected = false;
        }
    } else {
        _audio->setSendingEnabled(false);
    }
    if (_callbacks.networkStateUpdated) {
        _callbacks.networkStateUpdated(connected || _broadcastConnected, _keepBroadcastUntilConnected);
    }
}

void Ios6GroupInstanceInternal::requestRejoin() {
    if (_rejoinRequested) {
        return;
    }
    _rejoinRequested = true;
    if (_callbacks.rejoinNeeded) {
        _callbacks.rejoinNeeded();
    }
}

void Ios6GroupInstanceInternal::handlePathTimeout(int64_t nowMicros) {
    setConnected(false);
    _disconnectedSinceMicros = nowMicros;
    _selectedPath.reset();
    _mediaTransport->clearPath();
    bool hasUsablePath = false;
    for (size_t i = 0; i < _paths.size(); ++i) {
        const std::shared_ptr<IcePath> &path = _paths[i];
        if (path->failed || !path->socket) {
            continue;
        }
        hasUsablePath = true;
        path->succeeded = false;
        path->checksSent = 0;
        path->transactions.clear();
        path->nextCheckMicros = nowMicros;
    }
    if (!hasUsablePath) {
        createPaths(nowMicros);
    }
}

void Ios6GroupInstanceInternal::handleDtlsClosed(int64_t nowMicros) {
    syslog(LOG_NOTICE, "IOS6WEBRTC group.dtls.closed sinceReadyMs=%lld sctpPackets=%d rtcpPackets=%d", (long long)((nowMicros - _dtlsReadyMicros) / 1000), _tracedSctpPackets, _tracedRtcpPackets);
    if (_sctp) {
        _sctp->stop();
        _sctp.reset();
    }
    _dataChannelOpen = false;
    _mediaTransport->clearPath();
    _dtls.reset();
    _dtlsStarted = false;
    _dtlsReady = false;
    _srtp.reset();
    if (_connected) {
        setConnected(false);
    }
    _disconnectedSinceMicros = nowMicros;
}

void Ios6GroupInstanceInternal::logStatistics() {
    const MediaTransport::Statistics transport = _mediaTransport->statistics();
    if (!_requestedVideoChannels.empty()) {
        syslog(LOG_NOTICE, "IOS6WEBRTC group.video requested=%lu codecs=%lu channels=%lu sctpIn=%d established=%d open=%d constraints=%d",
            (unsigned long)_requestedVideoChannels.size(), (unsigned long)_videoPayloadTypes.size(),
            (unsigned long)_videoChannels.size(), _tracedSctpInPackets, _sctp && _sctp->canSend() ? 1 : 0,
            _dataChannelOpen ? 1 : 0, _sentConstraints ? 1 : 0);
        for (const auto &entry : _videoChannels) {
            const VideoReceiveStream::Statistics stats = entry.second.stream->statistics();
            syslog(LOG_NOTICE, "IOS6WEBRTC group.video.stream packets=%u frames=%u decoded=%u dropped=%u keyRequests=%u",
                entry.second.packets, stats.framesReceived, stats.framesDecoded, stats.framesDropped, stats.keyframeRequests);
        }
    }
    const Ios6GroupAudio::Statistics audio = _audio->statistics();
    syslog(
        LOG_NOTICE,
        "IOS6WEBRTC group.stats mode=%d connected=%d dtls=%d dtlsClosed=%d path=%s:%u tcp=%d paths=%u sctp=%d muted=%d "
        "sent=%llu recv=%llu rtpIn=%u decryptFail=%u sendFail=%u dropped=%u "
        "micFrames=%u audioSent=%u audioIn=%u sources=%u decoding=%u mixed=%u audible=%u speakerFrames=%u underruns=%u unitFailed=%d",
        (int)_mode,
        _connected ? 1 : 0,
        _dtlsReady ? 1 : 0,
        _dtls && _dtls->isClosed() ? 1 : 0,
        _selectedPath ? _selectedPath->candidate.host.c_str() : "-",
        _selectedPath ? (unsigned int)_selectedPath->candidate.port : 0U,
        _selectedPath && _selectedPath->candidate.tcp ? 1 : 0,
        (unsigned int)_paths.size(),
        _dataChannelOpen ? 1 : 0,
        _muted ? 1 : 0,
        (unsigned long long)transport.packetsSent,
        (unsigned long long)transport.packetsReceived,
        _receivedRtpPackets,
        transport.decryptFailures,
        transport.sendFailures,
        transport.droppedPackets,
        audio.inputFrames,
        audio.sentPackets,
        audio.receivedPackets,
        audio.sources,
        audio.decodingSources,
        audio.mixedFrames,
        audio.audibleFrames,
        audio.outputFrames,
        audio.outputUnderruns,
        audio.audioUnitFailed ? 1 : 0
    );
}

void Ios6GroupInstanceInternal::setConnectionMode(GroupConnectionMode mode, bool keepBroadcastIfWasEnabled) {
    const GroupConnectionMode previous = _mode;
    if (previous == mode) {
        return;
    }
    _mode = mode;
    const int64_t now = rtp::MonotonicMicros();
    _nextLevelsMicros = now;
    switch (mode) {
        case GroupConnectionModeNone:
            _keepBroadcastUntilConnected = false;
            _broadcast->stop();
            _broadcastConnected = false;
            resetRtc();
            if (_callbacks.networkStateUpdated) {
                _callbacks.networkStateUpdated(false, false);
            }
            break;
        case GroupConnectionModeRtc:
            _keepBroadcastUntilConnected = keepBroadcastIfWasEnabled && previous == GroupConnectionModeBroadcast && _broadcastConnected;
            if (!_keepBroadcastUntilConnected) {
                _broadcast->stop();
                _broadcastConnected = false;
            }
            startRtc(now);
            break;
        case GroupConnectionModeBroadcast:
            _keepBroadcastUntilConnected = false;
            resetRtc();
            _broadcastConnected = false;
            _audio->start(false);
            _broadcast->start(now);
            break;
    }
}

void Ios6GroupInstanceInternal::setIsMuted(bool isMuted) {
    _muted = isMuted;
    _audio->setMuted(isMuted);
}

void Ios6GroupInstanceInternal::setVolume(uint32_t ssrc, double volume) {
    _audio->setVolume(ssrc, (float)volume);
}

void Ios6GroupInstanceInternal::handleBroadcastCurrentTime(int64_t timestampMilliseconds) {
    _broadcast->handleCurrentTime(timestampMilliseconds, rtp::MonotonicMicros());
}

void Ios6GroupInstanceInternal::handleBroadcastPart(const GroupBroadcastPart &part) {
    _broadcast->handlePart(part, rtp::MonotonicMicros());
    if (part.status == GroupBroadcastPart::StatusSuccess && _broadcast->isActive() && !_broadcastConnected) {
        _broadcastConnected = true;
        if (_callbacks.networkStateUpdated) {
            _callbacks.networkStateUpdated(true, false);
        }
    }
}

void Ios6GroupInstanceInternal::handleRtp(rtp::MediaPacketRef &&packet) {
    rtp::RtpPacketView view;
    if (!view.parse(packet->data(), packet->size())) {
        return;
    }
    uint16_t transportSequence = 0;
    if (_audioExtensions.readTransportSequenceNumber(view, &transportSequence)) {
        _feedback.onPacket(transportSequence, packet->timeMicros);
    }
    const uint32_t ssrc = view.ssrc();
    if (ssrc == _localSsrc) {
        return;
    }
    ++_receivedRtpPackets;
    _lastMediaSsrc = ssrc;
    for (auto &entry : _videoChannels) {
        VideoChannel &channel = entry.second;
        if (ssrc != channel.ssrc && (!channel.rtxSsrc || ssrc != channel.rtxSsrc)) {
            if (!channel.layers.count(ssrc)) {
                for (const auto &layer : channel.layers) {
                    if (layer.second && layer.second == ssrc) return;
                }
                continue;
            }
            if (channel.lastPacketMicros && packet->timeMicros - channel.lastPacketMicros < 1000000) return;
            bool supported = false;
            for (const auto &type : _videoPayloadTypes) {
                if (type.id == view.payloadType()) supported = true;
            }
            if (!supported || !view.payloadSize()) return;
            selectVideoLayer(channel, ssrc);
            indexVideoStreams();
        }
        if (ssrc == channel.ssrc && view.payloadSize()) channel.lastPacketMicros = packet->timeMicros;
        const bool hasMedia = ssrc == channel.ssrc && view.payloadSize() != 0;
        if (channel.packets < 3 || (hasMedia && channel.lastMediaType != view.payloadType())) {
            if (hasMedia) channel.lastMediaType = view.payloadType();
            syslog(LOG_NOTICE, "IOS6WEBRTC group.video.rtp pt=%u bytes=%lu rtx=%d marker=%d",
                (unsigned int)view.payloadType(), (unsigned long)view.payloadSize(),
                ssrc == channel.rtxSsrc ? 1 : 0, view.marker() ? 1 : 0);
        }
        ++channel.packets;
        channel.stream->enqueuePacket(std::move(packet));
        return;
    }
    if (_keepBroadcastUntilConnected) {
        return;
    }
    _audio->handleIncomingRtp(view, _audioExtensions, packet->timeMicros);
}

void Ios6GroupInstanceInternal::handleRtcp(const rtp::MediaPacket &packet) {
    RtcpRouter router(this, packet.timeMicros);
    rtp::ParseRtcp(packet.data(), packet.size(), router);
}

void Ios6GroupInstanceInternal::handleSenderReport(uint32_t ssrc, const rtp::RtcpSenderInfo &info, int64_t arrivalMicros) {
    std::map<uint32_t, std::shared_ptr<VideoReceiveStream> >::iterator video = _videoStreamsBySsrc.find(ssrc);
    if (video != _videoStreamsBySsrc.end()) {
        video->second->onSenderReport(info, arrivalMicros);
        return;
    }
    _audio->onSenderReport(ssrc, info, arrivalMicros);
}

void Ios6GroupInstanceInternal::sendRtcpReport(int64_t nowMicros) {
    if (_localSsrc == 0) {
        return;
    }
    rtp::RtcpReportBlock blocks[kMaxReportBlocks];
    size_t count = _audio->makeReportBlocks(nowMicros, blocks, kMaxReportBlocks);
    for (std::map<std::string, VideoChannel>::iterator it = _videoChannels.begin(); it != _videoChannels.end() && count < kMaxReportBlocks; ++it) {
        if (it->second.stream && it->second.stream->makeReportBlock(nowMicros, &blocks[count])) {
            ++count;
        }
    }
    rtp::MediaPacketRef packet = rtp::AllocateMediaPacket();
    rtp::RtcpWriter writer(packet->data(), packet->capacity() - rtp::MediaPacket::kTailroom);
    rtp::RtcpSenderInfo senderInfo;
    bool written = false;
    if (_audio->makeSenderInfo(nowMicros, rtp::NtpNow(), &senderInfo)) {
        written = writer.addSenderReport(_localSsrc, senderInfo, blocks, count);
    } else {
        written = writer.addReceiverReport(_localSsrc, blocks, count);
    }
    if (!written) {
        return;
    }
    writer.addSourceDescription(_localSsrc, _localUfrag.c_str());
    packet->setSize(writer.size());
    if (_tracedRtcpPackets < kTracedPackets) {
        ++_tracedRtcpPackets;
        syslog(LOG_NOTICE, "IOS6WEBRTC group.rtcp.out sinceReadyMs=%lld bytes=%lu data=%s", (long long)((nowMicros - _dtlsReadyMicros) / 1000), (unsigned long)packet->size(), HexString(packet->data(), packet->size()).c_str());
    }
    packet->kind = rtp::MediaPacketRtcp;
    packet->timeMicros = nowMicros;
    _mediaTransport->sendMediaPacket(std::move(packet));
}

void Ios6GroupInstanceInternal::sendTransportFeedback() {
    if (_localSsrc == 0 || _lastMediaSsrc == 0 || !_feedback.hasPending()) {
        return;
    }
    rtp::MediaPacketRef packet = _feedback.buildPacket(_localSsrc, _lastMediaSsrc);
    if (packet) {
        packet->kind = rtp::MediaPacketRtcp;
        _mediaTransport->sendMediaPacket(std::move(packet));
    }
}

void Ios6GroupInstanceInternal::setRequestedVideoChannels(const std::vector<GroupVideoChannelRequest> &channels) {
    if (channels.empty() || _requestedVideoChannels.empty() || channels.front().endpointId != _requestedVideoChannels.front().endpointId) {
        _videoRetries = 0;
        _nextVideoRetryMicros = rtp::MonotonicMicros() + kVideoRetryMicros;
    }
    _requestedVideoChannels = channels;
    applyVideoChannels();
}

void Ios6GroupInstanceInternal::setVideoSink(const std::string &endpointId, const std::shared_ptr<VideoFrameSink> &sink) {
    std::map<std::string, std::shared_ptr<VideoSinkHub> >::iterator it = _videoSinks.find(endpointId);
    if (it == _videoSinks.end()) {
        if (!sink) {
            return;
        }
        std::shared_ptr<VideoSinkHub> hub(new VideoSinkHub());
        it = _videoSinks.insert(std::make_pair(endpointId, hub)).first;
    }
    it->second->setSink(sink);
}

void Ios6GroupInstanceInternal::applyVideoChannels() {
    std::map<std::string, VideoChannel> updated;
    if (_rtcStarted && !_videoPayloadTypes.empty()) {
        for (size_t i = 0; i < _requestedVideoChannels.size(); ++i) {
            const GroupVideoChannelRequest &request = _requestedVideoChannels[i];
            if (request.maxQuality == GroupVideoQualityNone || request.endpointId.empty() || request.ssrcGroups.empty()) {
                continue;
            }
            uint32_t primary = 0;
            for (size_t j = 0; j < request.ssrcGroups.size() && primary == 0; ++j) {
                if (request.ssrcGroups[j].semantics == "SIM" && !request.ssrcGroups[j].ssrcs.empty()) {
                    primary = request.ssrcGroups[j].ssrcs[0];
                }
            }
            if (primary == 0 && !request.ssrcGroups[0].ssrcs.empty()) {
                primary = request.ssrcGroups[0].ssrcs[0];
            }
            if (primary == 0) continue;
            std::map<uint32_t, uint32_t> layers;
            layers[primary] = 0;
            for (const auto &group : request.ssrcGroups) {
                if (group.semantics == "SIM") {
                    for (uint32_t source : group.ssrcs) {
                        if (source != 0) layers.insert(std::make_pair(source, 0U));
                    }
                } else if (group.semantics == "FID" && group.ssrcs.size() == 2 && group.ssrcs[0] != 0) {
                    layers[group.ssrcs[0]] = group.ssrcs[1];
                }
            }
            VideoChannel channel;
            const auto existing = _videoChannels.find(request.endpointId);
            if (existing != _videoChannels.end() && existing->second.stream &&
                layers.count(existing->second.ssrc) && layers[existing->second.ssrc] == existing->second.rtxSsrc) {
                channel = existing->second;
            }
            channel.layers.swap(layers);
            channel.endpointId = request.endpointId;
            if (!channel.stream) selectVideoLayer(channel, primary);
            channel.minQuality = request.minQuality;
            channel.maxQuality = request.maxQuality;
            updated.insert(std::make_pair(request.endpointId, channel));
        }
    }
    _videoChannels.swap(updated);
    indexVideoStreams();
    sendVideoConstraints();
}

void Ios6GroupInstanceInternal::selectVideoLayer(VideoChannel &channel, uint32_t source) {
    channel.ssrc = source;
    channel.rtxSsrc = channel.layers.find(source)->second;
    channel.lastPacketMicros = 0;
    channel.lastMediaType = -1;
    channel.packets = 0;
    std::shared_ptr<VideoSinkHub> &hub = _videoSinks[channel.endpointId];
    if (!hub) hub.reset(new VideoSinkHub());
    VideoReceiveStream::Configuration configuration;
    configuration.ssrc = channel.ssrc;
    configuration.rtxSsrc = channel.rtxSsrc;
    configuration.localSsrc = _localSsrc;
    configuration.payloadTypes = _videoPayloadTypes;
    configuration.extensions = _videoExtensions;
    channel.stream.reset(new VideoReceiveStream(configuration, _mediaTransport, hub));
}

void Ios6GroupInstanceInternal::indexVideoStreams() {
    _videoStreamsBySsrc.clear();
    for (const auto &entry : _videoChannels) {
        const VideoChannel &channel = entry.second;
        _videoStreamsBySsrc[channel.ssrc] = channel.stream;
        if (channel.rtxSsrc != 0) _videoStreamsBySsrc[channel.rtxSsrc] = channel.stream;
    }
}

void Ios6GroupInstanceInternal::sendVideoConstraints() {
    if (!_sctp || !_sctp->canSend()) {
        return;
    }
    json11::Json::object json;
    json.insert(std::make_pair("colibriClass", json11::Json("ReceiverVideoConstraints")));
    json11::Json::object defaultConstraints;
    defaultConstraints.insert(std::make_pair("maxHeight", json11::Json(0)));
    json.insert(std::make_pair("defaultConstraints", json11::Json(defaultConstraints)));
    json11::Json::array onStageEndpoints;
    json11::Json::object constraints;
    for (std::map<std::string, VideoChannel>::iterator it = _videoChannels.begin(); it != _videoChannels.end(); ++it) {
        json11::Json::object constraint;
        const int minHeight = VideoQualityHeight(it->second.minQuality);
        if (minHeight != 0) {
            constraint.insert(std::make_pair("minHeight", json11::Json(minHeight)));
        }
        constraint.insert(std::make_pair("maxHeight", json11::Json(VideoQualityHeight(it->second.maxQuality))));
        if (it->second.maxQuality == GroupVideoQualityFull) {
            onStageEndpoints.push_back(json11::Json(it->first));
        }
        constraints.insert(std::make_pair(it->first, json11::Json(constraint)));
    }
    json.insert(std::make_pair("onStageEndpoints", json11::Json(onStageEndpoints)));
    json.insert(std::make_pair("constraints", json11::Json(constraints)));
    _sentConstraints = _sctp->sendMessage(json11::Json(json).dump(), rtp::MonotonicMicros());
}

Ios6GroupInstance::Ios6GroupInstance(const GroupInstanceConfiguration &configuration, const GroupInstanceCallbacks &callbacks) :
_internal(new Ios6GroupInstanceInternal(configuration, callbacks)) {
}

Ios6GroupInstance::~Ios6GroupInstance() {
    _internal->stop();
}

void Ios6GroupInstance::emitJoinPayload(std::function<void(uint32_t ssrc, const std::string &payload)> completion) {
    Ios6GroupInstanceInternal *internal = _internal.get();
    _internal->post([internal, completion]() {
        internal->emitJoinPayload(completion);
    });
}

void Ios6GroupInstance::setJoinResponsePayload(const std::string &payload) {
    Ios6GroupInstanceInternal *internal = _internal.get();
    _internal->post([internal, payload]() {
        internal->setJoinResponsePayload(payload);
    });
}

void Ios6GroupInstance::setConnectionMode(GroupConnectionMode mode, bool keepBroadcastIfWasEnabled) {
    Ios6GroupInstanceInternal *internal = _internal.get();
    _internal->post([internal, mode, keepBroadcastIfWasEnabled]() {
        internal->setConnectionMode(mode, keepBroadcastIfWasEnabled);
    });
}

void Ios6GroupInstance::setIsMuted(bool isMuted) {
    Ios6GroupInstanceInternal *internal = _internal.get();
    _internal->post([internal, isMuted]() {
        internal->setIsMuted(isMuted);
    });
}

void Ios6GroupInstance::setVolume(uint32_t ssrc, double volume) {
    Ios6GroupInstanceInternal *internal = _internal.get();
    _internal->post([internal, ssrc, volume]() {
        internal->setVolume(ssrc, volume);
    });
}

void Ios6GroupInstance::setRequestedVideoChannels(const std::vector<GroupVideoChannelRequest> &channels) {
    Ios6GroupInstanceInternal *internal = _internal.get();
    _internal->post([internal, channels]() {
        internal->setRequestedVideoChannels(channels);
    });
}

void Ios6GroupInstance::setVideoSink(const std::string &endpointId, const std::shared_ptr<VideoFrameSink> &sink) {
    Ios6GroupInstanceInternal *internal = _internal.get();
    _internal->post([internal, endpointId, sink]() {
        internal->setVideoSink(endpointId, sink);
    });
}

void Ios6GroupInstance::handleBroadcastCurrentTime(int64_t timestampMilliseconds) {
    Ios6GroupInstanceInternal *internal = _internal.get();
    _internal->post([internal, timestampMilliseconds]() {
        internal->handleBroadcastCurrentTime(timestampMilliseconds);
    });
}

void Ios6GroupInstance::handleBroadcastPart(const GroupBroadcastPart &part) {
    Ios6GroupInstanceInternal *internal = _internal.get();
    _internal->post([internal, part]() {
        internal->handleBroadcastPart(part);
    });
}

void Ios6GroupInstance::stop() {
    _internal->stop();
}

}
}
