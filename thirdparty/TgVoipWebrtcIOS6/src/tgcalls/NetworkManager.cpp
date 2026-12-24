#include "NetworkManager.h"
#include "Ios6TurnClient.h"
#include "Ios6IceAgent.h"
#include "Ios6DtlsTransport.h"
#include "MediaTransport.h"
#include "group/Ios6GroupSctp.h"

#include "Message.h"
#include "rtp/RtpTime.h"
#include "rtp/SrtpSession.h"
#include "rtc_base/logging.h"

#include <algorithm>
#include <cstdio>
#include <cstring>
#include <cstdlib>
#include <errno.h>
#include <sstream>
#include <syslog.h>
#include <sys/time.h>
#include <unistd.h>
#include <sys/socket.h>
#include <arpa/inet.h>

#ifdef TGCALLS_LEGACY_VOICE_ONLY
#include <dispatch/dispatch.h>

#include "Ios6DiagnosticLog.h"

namespace tgcalls {

static const double kIos6ConnectTimeoutMs = 40000.0;
static const int kIos6DataChannelTickIntervalMs = 200;

static double Ios6LatencyNowMs() {
    struct timeval tv;
    gettimeofday(&tv, NULL);
    return ((double)tv.tv_sec * 1000.0) + ((double)tv.tv_usec / 1000.0);
}

template <typename StateType>
static StateType OGCompatTransportState(bool ready) {
    StateType result;
    result.isReadyToSendData = ready;
    result.isFailed = !ready;
    return result;
}

static Message OGCompatSignalingMessage(const CandidatesListMessage &payload) {
    Message result;
    result.data = payload;
    return result;
}

static cricket::Candidate OGCompatRelayCandidate(const char *sdp) {
    cricket::Candidate result;
    result.FromString(sdp);
    return result;
}

static unsigned long OGCompatCount(size_t value) {
    return (unsigned long)value;
}

static int OGCompatFlag(bool value) {
    return value ? 1 : 0;
}

NetworkManager::NetworkManager(
    rtc::Thread *thread,
    EncryptionKey encryptionKey,
    bool isOutgoing,
    bool enableP2P,
    bool enableTCP,
    bool enableStunMarking,
    std::vector<RtcServer> const &rtcServers,
    std::unique_ptr<Proxy> proxy,
    std::shared_ptr<MediaTransport> mediaTransport,
    std::function<void(const NetworkManager::State &)> stateUpdated,
    DecryptedMessageCallback transportMessageReceived,
    MessageCallback sendSignalingMessage,
    std::function<void(int delayMs, int cause)> sendTransportServiceAsync,
    std::function<void(const std::string &)> dataChannelMessageReceived) :
_thread(thread),
_mediaTransport(std::move(mediaTransport)),
_enableP2P(enableP2P),
_enableTCP(enableTCP),
_enableStunMarking(enableStunMarking),
_rtcServers(rtcServers),
_proxy(std::move(proxy)),
_transport(
    EncryptedConnection::Type::Transport,
    encryptionKey,
    &NetworkManager::ios56TransportServiceThunk,
    this),
_isOutgoing(isOutgoing),
_stateUpdated(std::move(stateUpdated)),
_transportMessageReceived(std::move(transportMessageReceived)),
_sendSignalingMessage(std::move(sendSignalingMessage)),
_dataChannelMessageReceived(std::move(dataChannelMessageReceived)) {
    (void)sendTransportServiceAsync;
}

void NetworkManager::ios56TransportServiceThunk(
        void *context,
        int delayMs,
        int cause) {
    NetworkManager *manager =
        static_cast<NetworkManager *>(context);

    syslog(
        LOG_NOTICE,
        "IOS6WEBRTC transport.service.thunk context=%p delay=%d cause=%d",
        context,
        delayMs,
        cause
    );

    if (manager != NULL) {
        manager->ios56ScheduleTransportService(delayMs, cause);
    }
}

void NetworkManager::ios56ScheduleTransportService(
        int delayMs,
        int cause) {
    syslog(
        LOG_NOTICE,
        "IOS6WEBRTC transport.service.schedule delay=%d cause=%d ready=%d",
        delayMs,
        cause,
        _ios6TransportReady ? 1 : 0
    );

    const std::weak_ptr<NetworkManager> weak(shared_from_this());
    rtc::Thread *thread = _thread;

    if (delayMs > 0) {
        const int64_t ns =
            (int64_t)delayMs * 1000000LL;

        dispatch_after(
            dispatch_time(DISPATCH_TIME_NOW, ns),
            dispatch_get_global_queue(
                DISPATCH_QUEUE_PRIORITY_DEFAULT,
                0
            ),
            ^{
                syslog(
                    LOG_NOTICE,
                    "IOS6WEBRTC transport.service.delay.fire delay=%d cause=%d",
                    delayMs,
                    cause
                );

                thread->PostTask([weak, cause]() {
                    const std::shared_ptr<NetworkManager> strong =
                        weak.lock();

                    if (!strong) {
                        return;
                    }

                    syslog(
                        LOG_NOTICE,
                        "IOS6WEBRTC transport.service.fire cause=%d ready=%d",
                        cause,
                        strong->_ios6TransportReady ? 1 : 0
                    );

                    strong->sendTransportService(cause);
                });
            }
        );

        return;
    }

    thread->PostTask([weak, cause]() {
        const std::shared_ptr<NetworkManager> strong =
            weak.lock();

        if (!strong) {
            return;
        }

        syslog(
            LOG_NOTICE,
            "IOS6WEBRTC transport.service.fire cause=%d ready=%d",
            cause,
            strong->_ios6TransportReady ? 1 : 0
        );

        strong->sendTransportService(cause);
    });
}



void NetworkManager::ios56ScheduleTurnMaintenance() {
    if (_ios6TurnFd < 0 || !_ios6TransportReady) {
        return;
    }

    uint32_t lifetime = _ios6TurnLifetimeSeconds;
    if (lifetime < 30) lifetime = 60;

    uint32_t delaySeconds = lifetime / 3;
    if (delaySeconds < 15) delaySeconds = 15;
    if (delaySeconds > 30) delaySeconds = 30;
    if (_ios6Relay && _ios6Relay->isReflector()) delaySeconds = 10;

    const int64_t ns = (int64_t)delaySeconds * 1000000000LL;
    const std::weak_ptr<NetworkManager> weak(shared_from_this());
    rtc::Thread *thread = _thread;

    syslog(
        LOG_NOTICE,
        "IOS6LAT turn.maintenance.schedule lifetime=%u delay=%u",
        (unsigned int)_ios6TurnLifetimeSeconds,
        (unsigned int)delaySeconds
    );

    dispatch_after(
        dispatch_time(DISPATCH_TIME_NOW, ns),
        dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0),
        ^{
            thread->PostTask([weak]() {
                const std::shared_ptr<NetworkManager> strong = weak.lock();
                if (!strong) return;
                strong->ios56PerformTurnMaintenance();
            });
        }
    );
}

void NetworkManager::ios56PerformTurnMaintenance() {
    if (!_ios6TransportReady) {
        return;
    }

    if (_ios6Relay && _ios6Relay->isReflector()) {
        std::string error;
        if (!_ios6Relay->sendHello(&error)) {
            syslog(LOG_NOTICE, "IOS6WEBRTC reflector.keepalive.fail error=%s", error.c_str());
        }
        ios56ScheduleTurnMaintenance();
        return;
    }

    if (_ios6TurnFd < 0 ||
        _ios6TurnRealm.empty() ||
        _ios6TurnNonce.empty()) {
        return;
    }

    ++_ios6TurnMaintenanceTick;

    std::string refreshError;
    const bool refreshSent = Ios6TurnRefreshAllocationNoWait(
        *_ios6TurnSocket,
        _ios6TurnServer,
        _ios6TurnRealm,
        _ios6TurnNonce,
        600,
        &refreshError
    );

    bool permissionSent = true;
    std::string permissionError;

    if ((_ios6TurnMaintenanceTick % 4U) == 0U &&
        !_ios6SelectedPeerHost.empty() &&
        _ios6SelectedPeerPort != 0) {
        permissionSent = Ios6TurnRefreshPermissionNoWait(
            *_ios6TurnSocket,
            _ios6TurnServer,
            _ios6TurnRealm,
            _ios6TurnNonce,
            _ios6SelectedPeerHost,
            _ios6SelectedPeerPort,
            &permissionError
        );
    }

    syslog(
        LOG_NOTICE,
        "IOS6LAT turn.maintenance tick=%u allocation=%d permission=%d allocErr=%s permErr=%s",
        _ios6TurnMaintenanceTick,
        refreshSent ? 1 : 0,
        permissionSent ? 1 : 0,
        refreshError.c_str(),
        permissionError.c_str()
    );

    ios56ScheduleTurnMaintenance();
}

void NetworkManager::setIos6DtlsParameters(
    X509 *certificate,
    EVP_PKEY *privateKey,
    const std::string &remoteHash,
    const std::string &remoteFingerprint,
    const std::string &remoteSetup
) {
    syslog(
        LOG_NOTICE,
        "IOS6WEBRTC dtls.network.params hash=%s setup=%s fingerprint=%s",
        remoteHash.c_str(),
        remoteSetup.c_str(),
        remoteFingerprint.c_str()
    );

    if (!_ios6DtlsTransport) {
        _ios6DtlsTransport.reset(
            new Ios6DtlsTransport(
                [this](
                    const uint8_t *data,
                    size_t size
                ) -> bool {

                    if (!_ios6TransportReady ||
                        _ios6TurnFd < 0 ||
                        _ios6SelectedPeerHost.empty() ||
                        _ios6SelectedPeerPort == 0 ||
                        data == NULL ||
                        size == 0) {

                        syslog(
                            LOG_ERR,
                            "IOS6WEBRTC dtls.tx.notReady fd=%d ready=%d bytes=%lu",
                            _ios6TurnFd,
                            _ios6TransportReady ? 1 : 0,
                            (unsigned long)size
                        );

                        return false;
                    }

                    std::string error;

                    syslog(
                        LOG_NOTICE,
                        "IOS6WEBRTC dtls.tx contentType=%u bytes=%lu peer=%s:%u",
                        (unsigned int)data[0],
                        (unsigned long)size,
                        _ios6SelectedPeerHost.c_str(),
                        (unsigned int)_ios6SelectedPeerPort
                    );

                    const bool sent =
                        Ios6RelaySendData(
                            *_ios6Relay,
                            _ios6SelectedPeerHost,
                            _ios6SelectedPeerPort,
                            data,
                            size,
                            &error
                        );

                    syslog(
                        LOG_NOTICE,
                        "IOS6WEBRTC dtls.tx.result ok=%d bytes=%lu error=%s",
                        sent ? 1 : 0,
                        (unsigned long)size,
                        error.c_str()
                    );

                    if (sent) {
                        addTrafficStats(
                            size,
                            false
                        );
                    }

                    return sent;
                }
            )
        );

        _ios6DtlsTransport->setApplicationDataCallback(
            [this](const uint8_t *data, size_t size) {
                if (_ios6DataChannel) {
                    _ios6DataChannel->receivePacket(data, size, rtp::MonotonicMicros());
                }
            }
        );
    }

    if (!_ios6DtlsTransport->configure(
            certificate,
            privateKey,
            remoteHash,
            remoteFingerprint,
            remoteSetup,
            _isOutgoing
        )) {

        syslog(
            LOG_ERR,
            "IOS6WEBRTC dtls.network.configure.failed"
        );

        return;
    }

    ios56MaybeStartDtls();
}

void NetworkManager::ios56MaybeStartDtls() {
    if (!_ios6TransportReady ||
        !_ios6DtlsTransport ||
        !_ios6DtlsTransport->isConfigured() ||
        _ios6DtlsTransport->isStarted() ||
        _ios6DtlsTransport->isFailed() ||
        _ios6DtlsTransport->isReady()) {

        return;
    }

    syslog(
        LOG_NOTICE,
        "IOS6WEBRTC dtls.network.start transportReady=%d role=%s",
        _ios6TransportReady ? 1 : 0,
        _ios6DtlsTransport->isClient()
            ? "client"
            : "server"
    );

    if (!_ios6DtlsTransport->start()) {
        ios56ApplyDtlsState();
        return;
    }

    ios56ApplyDtlsState();
    ios56ScheduleDtlsTimer();
}

void NetworkManager::ios56ApplyDtlsState() {
    if (!_ios6DtlsTransport) {
        return;
    }

    if (_ios6DtlsTransport->isFailed()) {
        if (_ios6DtlsStateAnnounced) {
            return;
        }

        _ios6DtlsStateAnnounced = true;
        _mediaTransport->clearPath();

        syslog(
            LOG_ERR,
            "IOS6WEBRTC dtls.network.failed"
        );

        if (_stateUpdated) {
            _stateUpdated(OGCompatTransportState<State>(false));
        }

        return;
    }

    if (!_ios6DtlsTransport->isReady() ||
        _ios6DtlsStateAnnounced) {

        return;
    }

    _ios6DtlsStateAnnounced = true;

    syslog(
        LOG_NOTICE,
        "IOS6WEBRTC dtls.network.ready exporter=%lu",
        (unsigned long)
            _ios6DtlsTransport
                ->srtpKeyMaterial()
                .size()
    );

    const std::shared_ptr<rtp::SrtpSession> srtp = rtp::SrtpSession::createFromDtlsKeyingMaterial(
        _ios6DtlsTransport->srtpKeyMaterial(),
        _ios6DtlsTransport->isClient()
    );

    if (!srtp) {
        syslog(
            LOG_ERR,
            "IOS6WEBRTC srtp.session.create.failed"
        );

        if (_stateUpdated) {
            _stateUpdated(OGCompatTransportState<State>(false));
        }

        return;
    }

    _mediaTransport->setPath(
        _ios6Relay,
        _ios6SelectedPeerHost,
        _ios6SelectedPeerPort,
        srtp
    );
    _ios6Ice->releaseUnselectedLinks();

    if (_stateUpdated) {
        _stateUpdated(OGCompatTransportState<State>(true));
    }

    ios56StartDataChannel();
}

void NetworkManager::ios56StartDataChannel() {
    if (_ios6DataChannel) {
        return;
    }

    _ios6DataChannel.reset(new group::Ios6GroupSctp(
        [this](const uint8_t *data, size_t size) {
            if (_ios6DtlsTransport && !_ios6DtlsTransport->sendApplicationData(data, size)) {
                syslog(LOG_NOTICE, "IOS6WEBRTC datachannel.write.failed bytes=%lu", OGCompatCount(size));
            }
        },
        [this](const std::string &message) {
            if (_dataChannelMessageReceived) {
                _dataChannelMessageReceived(message);
            }
        },
        [](bool isOpen) {
            syslog(LOG_NOTICE, "IOS6WEBRTC datachannel.state open=%d", OGCompatFlag(isOpen));
        }
    ));
    _ios6DataChannel->start(rtp::MonotonicMicros(), 0);
    ios56ScheduleDataChannelTick();
}

void NetworkManager::ios56ScheduleDataChannelTick() {
    const std::weak_ptr<NetworkManager> weak(shared_from_this());
    _thread->PostDelayedTask([weak]() {
        const std::shared_ptr<NetworkManager> strong = weak.lock();
        if (!strong || strong->_ios6ConnectionFailed || !strong->_ios6DataChannel) {
            return;
        }
        strong->_ios6DataChannel->tick(rtp::MonotonicMicros());
        strong->ios56ScheduleDataChannelTick();
    }, webrtc::TimeDelta::Millis(kIos6DataChannelTickIntervalMs));
}

void NetworkManager::ios56ScheduleDtlsTimer() {
    const std::weak_ptr<NetworkManager> weak(
        shared_from_this()
    );

    const int64_t delay =
        (int64_t)250 *
        (int64_t)NSEC_PER_MSEC;

    dispatch_after(
        dispatch_time(
            DISPATCH_TIME_NOW,
            delay
        ),
        dispatch_get_global_queue(
            DISPATCH_QUEUE_PRIORITY_DEFAULT,
            0
        ),
        ^{
            const std::shared_ptr<NetworkManager> strong =
                weak.lock();

            if (!strong ||
                !strong->_ios6DtlsTransport ||
                strong->_ios6DtlsTransport->isReady() ||
                strong->_ios6DtlsTransport->isFailed()) {

                return;
            }

            strong->_thread->PostTask(
                [weak]() {
                    const std::shared_ptr<NetworkManager> inner =
                        weak.lock();

                    if (!inner ||
                        !inner->_ios6DtlsTransport ||
                        inner->_ios6DtlsTransport->isReady() ||
                        inner->_ios6DtlsTransport->isFailed()) {

                        return;
                    }

                    inner->_ios6DtlsTransport
                        ->handleTimeout();

                    inner->ios56ApplyDtlsState();

                    if (!inner->_ios6DtlsTransport->isReady() &&
                        !inner->_ios6DtlsTransport->isFailed()) {

                        inner->ios56ScheduleDtlsTimer();
                    }
                }
            );
        }
    );
}

void NetworkManager::ios56FailConnection() {
    if (_ios6ConnectionFailed) {
        return;
    }

    _ios6ConnectionFailed = true;
    _ios6TransportReady = false;
    _mediaTransport->clearPath();
    if (_ios6Ice) {
        _ios6Ice->stop();
    }

    syslog(
        LOG_NOTICE,
        "IOS6WEBRTC transport.failed"
    );

    if (_stateUpdated) {
        _stateUpdated(OGCompatTransportState<State>(false));
    }
}

NetworkManager::~NetworkManager() {
    _ios6TransportReady = false;
    _mediaTransport->clearPath();
    if (_ios6Ice) {
        _ios6Ice->stop();
    }
}

void NetworkManager::start() {
    _ios6ConnectStartMs = Ios6LatencyNowMs();

    static const char iceAlphabet[] =
        "abcdefghijklmnopqrstuvwxyz"
        "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        "0123456789";

    _localIceParameters.ufrag.clear();
    _localIceParameters.pwd.clear();

    for (size_t i = 0; i < 8; ++i) {
        _localIceParameters.ufrag.push_back(
            iceAlphabet[arc4random() % (sizeof(iceAlphabet) - 1)]
        );
    }

    for (size_t i = 0; i < 24; ++i) {
        _localIceParameters.pwd.push_back(
            iceAlphabet[arc4random() % (sizeof(iceAlphabet) - 1)]
        );
    }

    _localIceParameters.supportsRenomination = true;
    _ios6IceTieBreaker =
        ((uint64_t)arc4random() << 32) |
        (uint64_t)arc4random();

    syslog(LOG_NOTICE, "IOS6WEBRTC core.revision ice=2 audio=2");

    syslog(
        LOG_NOTICE,
        "IOS6WEBRTC cxx.network.localIce ufragLen=%lu pwdLen=%lu controlling=%d tie=%llu",
        OGCompatCount(_localIceParameters.ufrag.size()),
        OGCompatCount(_localIceParameters.pwd.size()),
        OGCompatFlag(_isOutgoing),
        (unsigned long long)_ios6IceTieBreaker
    );

    ios56ScheduleConnectionTimeout();
    announceLocalCandidate(std::string());
    ios56StartIce();
}

void NetworkManager::announceLocalCandidate(const std::string &sdp) {
    if (!_sendSignalingMessage) {
        return;
    }

    CandidatesListMessage announcedCandidates;
    announcedCandidates.iceParameters = _localIceParameters;
    if (!sdp.empty()) {
        announcedCandidates.candidates.push_back(OGCompatRelayCandidate(sdp.c_str()));
    }

    _sendSignalingMessage(OGCompatSignalingMessage(announcedCandidates));
}

void NetworkManager::ios56StartIce() {
    const std::shared_ptr<MediaTransport> mediaTransport = _mediaTransport;

    Ios6IceAgent::Callbacks callbacks;
    callbacks.candidateGathered = [this](const std::string &sdp) {
        announceLocalCandidate(sdp);
    };
    callbacks.routeSelected = [this](const Ios6IceAgent::Route &route) {
        ios56RouteSelected(route);
    };
    callbacks.datagramReceived = [this](const std::shared_ptr<Ios6RelayConnection> &relay, const std::string &peerHost, uint16_t peerPort, const std::shared_ptr<std::vector<uint8_t>> &payload) {
        ios56DatagramReceived(relay, peerHost, peerPort, *payload);
    };
    callbacks.mediaDatagramReceived = [mediaTransport](const uint8_t *data, size_t size) {
        return mediaTransport->handleIncomingDatagram(data, size, rtp::MonotonicMicros());
    };
    callbacks.failed = [this]() {
        ios56FailConnection();
    };

    _ios6Ice.reset(new Ios6IceAgent(_thread, _isOutgoing, _enableTCP, _rtcServers, _localIceParameters, _ios6IceTieBreaker, _proxy.get(), callbacks));
    _ios6Ice->start();
}

void NetworkManager::ios56ApplyRoute(const Ios6IceAgent::Route &route) {
    _ios6Relay = route.relay;
    _ios6TurnSocket = route.socket;
    _ios6TurnFd = route.socket->descriptor();
    _ios6TurnServer = route.server;
    _ios6TurnRealm = route.realm;
    _ios6TurnNonce = route.nonce;
    _ios6TurnLifetimeSeconds = route.lifetimeSeconds != 0 ? route.lifetimeSeconds : 60;
    _ios6SelectedPeerHost = route.peerHost;
    _ios6SelectedPeerPort = route.peerPort;

    syslog(
        LOG_NOTICE,
        "IOS6WEBRTC transport.ready fd=%d reflector=%d tcp=%d peer=%s:%u",
        _ios6TurnFd,
        OGCompatFlag(_ios6Relay->isReflector()),
        OGCompatFlag(_ios6TurnSocket->isTcp()),
        _ios6SelectedPeerHost.c_str(),
        (unsigned int)_ios6SelectedPeerPort
    );

    if (_ios6TransportReady) {
        return;
    }
    _ios6TransportReady = true;
    ios56ScheduleTurnMaintenance();
}

void NetworkManager::ios56RouteSelected(const Ios6IceAgent::Route &route) {
    if (_ios6ConnectionFailed) {
        return;
    }

    ios56ApplyRoute(route);

    if (_ios6DtlsTransport && _ios6DtlsTransport->isConfigured()) {
        ios56MaybeStartDtls();
        ios56ApplyDtlsState();
        return;
    }

    _ios6Ice->releaseUnselectedLinks();
    if (_stateUpdated) {
        _stateUpdated(OGCompatTransportState<State>(true));
    }
}

void NetworkManager::ios56DatagramReceived(const std::shared_ptr<Ios6RelayConnection> &relay, const std::string &peerHost, uint16_t peerPort, const std::vector<uint8_t> &payload) {
    if (_ios6ConnectionFailed || payload.empty()) {
        return;
    }

    const bool dtlsConfigured = _ios6DtlsTransport && _ios6DtlsTransport->isConfigured();
    const bool dtlsRecord = dtlsConfigured && Ios6DtlsTransport::looksLikeDtls(&payload[0], payload.size());
    const bool fromRoute = _ios6TransportReady && relay == _ios6Relay && peerHost == _ios6SelectedPeerHost && peerPort == _ios6SelectedPeerPort;

    if (!fromRoute) {
        Ios6IceAgent::Route route;
        if (!dtlsRecord || _ios6MediaPeerLocked || !_ios6Ice->adoptRoute(relay, peerHost, peerPort, &route)) {
            return;
        }
        ios56ApplyRoute(route);
        ios56MaybeStartDtls();
    }

    addTrafficStats(payload.size(), true);

    if (!dtlsConfigured) {
        auto decrypted = _transport.handleIncomingPacket((const char *)&payload[0], payload.size());
        if (decrypted && _transportMessageReceived) {
            _transportMessageReceived(std::move(decrypted->main));
            for (auto &message : decrypted->additional) {
                _transportMessageReceived(std::move(message));
            }
        }
        return;
    }

    if (!dtlsRecord) {
        return;
    }

    _ios6MediaPeerLocked = true;
    _ios6DtlsTransport->receiveDatagram(&payload[0], payload.size());
    ios56ApplyDtlsState();
}

bool NetworkManager::ios56IsConnected() const {
    if (!_ios6TransportReady) {
        return false;
    }
    if (_ios6DtlsTransport && _ios6DtlsTransport->isConfigured()) {
        return _ios6DtlsTransport->isReady();
    }
    return true;
}

void NetworkManager::ios56ScheduleConnectionTimeout() {
    const std::weak_ptr<NetworkManager> weak(shared_from_this());
    rtc::Thread *thread = _thread;
    dispatch_after(
        dispatch_time(DISPATCH_TIME_NOW, 1000000000LL),
        dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0),
        ^{
            thread->PostTask([weak]() {
                const std::shared_ptr<NetworkManager> strong = weak.lock();
                if (!strong) return;
                strong->checkConnectionTimeout();
            });
        }
    );
}

void NetworkManager::receiveSignalingMessage(
        DecryptedMessage &&message) {
    const CandidatesListMessage *candidates =
        absl::get_if<CandidatesListMessage>(
            &message.message.data
        );
    if (candidates == nullptr) {
        RTC_LOG(LS_INFO)
            << "IOS6WEBRTC network.stub.unexpectedSignaling";
        return;
    }
    if (!_ios6Ice) {
        return;
    }

    if (!candidates->iceParameters.ufrag.empty() &&
        !candidates->iceParameters.pwd.empty()) {
        _remoteIceParameters = candidates->iceParameters;
        _ios6Ice->setRemoteParameters(candidates->iceParameters);
    }

    for (size_t i = 0; i < candidates->candidates.size(); ++i) {
        const std::string sdp = candidates->candidates[i].ToString();

        syslog(
            LOG_NOTICE,
            "IOS6WEBRTC cxx.network.remoteCandidate index=%lu sdp=%s",
            (unsigned long)i,
            sdp.c_str()
        );

        std::istringstream stream(sdp);
        std::vector<std::string> fields;
        std::string field;
        while (stream >> field) {
            fields.push_back(field);
        }
        if (fields.size() < 6 || fields[1] != "1" || (fields[2] != "udp" && fields[2] != "UDP")) {
            continue;
        }

        const unsigned long port = strtoul(fields[5].c_str(), NULL, 10);
        if (port == 0 || port > 65535UL) {
            continue;
        }
        _ios6Ice->addRemoteCandidate(fields[4], (uint16_t)port);
    }

    ios56MaybeStartDtls();
    ios56ApplyDtlsState();
}

uint32_t NetworkManager::sendMessage(
        const Message &message) {

    if (const CandidatesListMessage *candidates =
            absl::get_if<CandidatesListMessage>(
                &message.data
            )) {
        if (_sendSignalingMessage) {
            _sendSignalingMessage(
                OGCompatSignalingMessage(*candidates)
            );
        }

        return 0;
    }

    if (!_ios6TransportReady ||
        _ios6TurnFd < 0 ||
        _ios6SelectedPeerHost.empty() ||
        _ios6SelectedPeerPort == 0) {
        syslog(
            LOG_NOTICE,
            "IOS6WEBRTC transport.send.notReady fd=%d ready=%d peer=%s:%u",
            _ios6TurnFd,
            _ios6TransportReady ? 1 : 0,
            _ios6SelectedPeerHost.c_str(),
            (unsigned int)_ios6SelectedPeerPort
        );

        return 0;
    }

    if (_ios6DtlsTransport &&
        _ios6DtlsTransport->isConfigured()) {
        return 0;
    }

    syslog(
        LOG_NOTICE,
        "IOS6WEBRTC transport.send.prepare audio=%d",
        absl::get_if<AudioDataMessage>(
            &message.data
        ) ? 1 : 0
    );

    if (const auto prepared =
            _transport.prepareForSending(
                message
            )) {
        std::string sendError;

        const bool sent =
            Ios6RelaySendData(
                *_ios6Relay,
                _ios6SelectedPeerHost,
                _ios6SelectedPeerPort,
                prepared->bytes.data(),
                prepared->bytes.size(),
                &sendError
            );

        syslog(
            LOG_NOTICE,
            "IOS6WEBRTC transport.send.result ok=%d counter=%u bytes=%lu peer=%s:%u error=%s",
            sent ? 1 : 0,
            (unsigned int)prepared->counter,
            (unsigned long)prepared->bytes.size(),
            _ios6SelectedPeerHost.c_str(),
            (unsigned int)_ios6SelectedPeerPort,
            sendError.c_str()
        );

        if (sent) {
            addTrafficStats(
                prepared->bytes.size(),
                false
            );

            return prepared->counter;
        }

        return 0;
    }

    syslog(
        LOG_NOTICE,
        "IOS6WEBRTC transport.send.prepare.none"
    );

    return 0;
}

void NetworkManager::sendTransportService(
        int cause) {

    if (_ios6DtlsTransport &&
        _ios6DtlsTransport->isConfigured()) {

        syslog(
            LOG_NOTICE,
            "IOS6WEBRTC transport.service.dtlsMode.skip cause=%d",
            cause
        );

        return;
    }
    if (!_ios6TransportReady ||
        _ios6TurnFd < 0 ||
        _ios6SelectedPeerHost.empty() ||
        _ios6SelectedPeerPort == 0) {
        syslog(
            LOG_NOTICE,
            "IOS6WEBRTC transport.service.skip cause=%d ready=%d fd=%d",
            cause,
            _ios6TransportReady ? 1 : 0,
            _ios6TurnFd
        );

        return;
    }

    if (const auto prepared =
            _transport.prepareForSendingService(
                cause
            )) {
        std::string sendError;

        const bool sent =
            Ios6RelaySendData(
                *_ios6Relay,
                _ios6SelectedPeerHost,
                _ios6SelectedPeerPort,
                prepared->bytes.data(),
                prepared->bytes.size(),
                &sendError
            );

        syslog(
            LOG_NOTICE,
            "IOS6WEBRTC transport.service.send cause=%d ok=%d bytes=%lu error=%s",
            cause,
            sent ? 1 : 0,
            (unsigned long)prepared->bytes.size(),
            sendError.c_str()
        );

        if (sent) {
            addTrafficStats(
                prepared->bytes.size(),
                false
            );
        }
    } else {
        syslog(
            LOG_NOTICE,
            "IOS6WEBRTC transport.service.none cause=%d",
            cause
        );
    }
}

void NetworkManager::setIsLocalNetworkLowCost(
        bool isLocalNetworkLowCost) {
    _isLocalNetworkLowCost =
        isLocalNetworkLowCost;
}

TrafficStats NetworkManager::getNetworkStats() {
    const MediaTransport::Statistics media = _mediaTransport->statistics();
    if (media.bytesSent > _mediaBytesSentAccounted || media.bytesReceived > _mediaBytesReceivedAccounted) {
        addTrafficStats((int64_t)(media.bytesSent - _mediaBytesSentAccounted), false);
        addTrafficStats((int64_t)(media.bytesReceived - _mediaBytesReceivedAccounted), true);
        _mediaBytesSentAccounted = media.bytesSent;
        _mediaBytesReceivedAccounted = media.bytesReceived;
    }

    TrafficStats stats;

    stats.bytesSentWifi =
        _trafficStatsWifi.outgoing;
    stats.bytesReceivedWifi =
        _trafficStatsWifi.incoming;

    stats.bytesSentMobile =
        _trafficStatsCellular.outgoing;
    stats.bytesReceivedMobile =
        _trafficStatsCellular.incoming;

    return stats;
}

void NetworkManager::fillCallStats(
        CallStats &) {
}

void NetworkManager::logCurrentNetworkState() {
}

void NetworkManager::checkConnectionTimeout() {
    if (_ios6ConnectionFailed || ios56IsConnected()) {
        return;
    }

    if (Ios6LatencyNowMs() - _ios6ConnectStartMs < kIos6ConnectTimeoutMs) {
        ios56ScheduleConnectionTimeout();
        return;
    }

    syslog(
        LOG_NOTICE,
        "IOS6WEBRTC transport.connect.timeout ready=%d",
        OGCompatFlag(_ios6TransportReady)
    );

    ios56FailConnection();
}

void NetworkManager::candidateGathered(
        cricket::IceTransportInternal *,
        const cricket::Candidate &) {
}

void NetworkManager::candidateGatheringState(
        cricket::IceTransportInternal *) {
}

void NetworkManager::transportStateChanged(
        cricket::IceTransportInternal *) {
}

void NetworkManager::transportReadyToSend(
        cricket::IceTransportInternal *) {
}

void NetworkManager::transportPacketReceived(
        rtc::PacketTransportInternal *,
        const char *,
        size_t,
        const int64_t &,
        int) {
}

void NetworkManager::transportRouteChanged(
        absl::optional<rtc::NetworkRoute>) {
}

void NetworkManager::addTrafficStats(
        int64_t byteCount,
        bool isIncoming) {
    if (_isLocalNetworkLowCost) {
        if (isIncoming) {
            _trafficStatsWifi.incoming +=
                byteCount;
        } else {
            _trafficStatsWifi.outgoing +=
                byteCount;
        }
    } else {
        if (isIncoming) {
            _trafficStatsCellular.incoming +=
                byteCount;
        } else {
            _trafficStatsCellular.outgoing +=
                byteCount;
        }
    }
}

} // namespace tgcalls

#else

#error "Recovered NetworkManager.cpp currently supports only TGCALLS_LEGACY_VOICE_ONLY"

#endif