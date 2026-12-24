#include "Ios6IceAgent.h"

#include "Ios6TurnClient.h"

#include <algorithm>
#include <dispatch/dispatch.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <syslog.h>
#include <unistd.h>

#include "Ios6DiagnosticLog.h"

namespace tgcalls {

namespace {

const int64_t kTickIntervalMs = 50;
const int64_t kIdleTickIntervalMs = 1000;
const int64_t kLinkRetryDelayMs = 2000;
const double kRetransmitInitialMs = 500.0;
const double kRetransmitMaxMs = 1600.0;
const double kTriggeredCheckDelayMs = 48.0;
const double kControlledSettleMs = 1500.0;
const double kReflectorHelloIntervalMs = 5000.0;
const double kReceiverTransientErrorGraceMs = 10000.0;
const useconds_t kReceiverRetryDelayUs = 50000;
const int kLinkOpenAttempts = 3;
const int kPermissionSends = 3;
const size_t kMaxPairs = 64;
const size_t kMaxRemoteCandidates = 32;
const uint16_t kStunBindingRequest = 0x0001;
const uint16_t kStunBindingSuccess = 0x0101;
const uint32_t kRelayTypePreferenceUdp = 2;
const uint32_t kRelayTypePreferenceTcp = 1;

class MutexLock {
public:
    explicit MutexLock(pthread_mutex_t *mutex) : _mutex(mutex) {
        pthread_mutex_lock(_mutex);
    }

    ~MutexLock() {
        pthread_mutex_unlock(_mutex);
    }

private:
    MutexLock(const MutexLock &) = delete;
    MutexLock &operator=(const MutexLock &) = delete;

    pthread_mutex_t *_mutex;
};

double NowMs() {
    struct timeval now;
    gettimeofday(&now, NULL);
    return ((double)now.tv_sec * 1000.0) + ((double)now.tv_usec / 1000.0);
}

bool ReceiveErrorIsTransient(int errorCode) {
    switch (errorCode) {
        case ECONNREFUSED:
        case ENETDOWN:
        case ENETUNREACH:
        case ENETRESET:
        case EHOSTDOWN:
        case EHOSTUNREACH:
        case ENOBUFS:
            return true;
        default:
            return false;
    }
}

bool SameServer(const RtcServer &left, const RtcServer &right) {
    return left.id == right.id && left.host == right.host && left.port == right.port && left.login == right.login && left.isTcp == right.isTcp;
}

}

struct Ios6IceAgent::Opened {
    bool ok = false;
    std::string error;
    std::shared_ptr<Ios6TurnSocket> socket;
    std::shared_ptr<Ios6RelayConnection> relay;
    std::string realm;
    std::string nonce;
    std::string candidateHost;
    uint16_t candidatePort = 0;
    uint32_t lifetimeSeconds = 0;
};

Ios6IceAgent::Gate::Gate() : _closed(false) {
    pthread_mutex_init(&_mutex, NULL);
}

Ios6IceAgent::Gate::~Gate() {
    pthread_mutex_destroy(&_mutex);
}

void Ios6IceAgent::Gate::close() {
    MutexLock lock(&_mutex);
    _closed = true;
}

bool Ios6IceAgent::Gate::isClosed() {
    MutexLock lock(&_mutex);
    return _closed;
}

Ios6IceAgent::Credentials::Credentials(const std::string &localUfrag, const std::string &localPassword) :
_localUfrag(localUfrag),
_localPassword(localPassword) {
    pthread_mutex_init(&_mutex, NULL);
}

Ios6IceAgent::Credentials::~Credentials() {
    pthread_mutex_destroy(&_mutex);
}

void Ios6IceAgent::Credentials::setRemoteUfrag(const std::string &remoteUfrag) {
    MutexLock lock(&_mutex);
    _remoteUfrag = remoteUfrag;
}

void Ios6IceAgent::Credentials::read(std::string *localUfrag, std::string *localPassword, std::string *remoteUfrag) {
    MutexLock lock(&_mutex);
    *localUfrag = _localUfrag;
    *localPassword = _localPassword;
    *remoteUfrag = _remoteUfrag;
}

Ios6IceAgent::Ios6IceAgent(rtc::Thread *thread, bool controlling, bool enableTCP, const std::vector<RtcServer> &servers, const PeerIceParameters &localParameters, uint64_t tieBreaker, const Proxy *proxy, const Callbacks &callbacks) :
_thread(thread),
_controlling(controlling),
_localParameters(localParameters),
_tieBreaker(tieBreaker),
_proxy(proxy != NULL ? new Proxy(*proxy) : NULL),
_callbacks(callbacks),
_credentials(new Credentials(localParameters.ufrag, localParameters.pwd)) {
    for (size_t i = 0; i < servers.size(); ++i) {
        const RtcServer &server = servers[i];
        if (!server.isTurn || server.host.empty() || server.port == 0 || (server.isTcp && !enableTCP)) {
            continue;
        }
        bool known = false;
        for (size_t j = 0; j < _links.size() && !known; ++j) {
            known = SameServer(_links[j]->server, server);
        }
        if (known) {
            continue;
        }
        std::shared_ptr<Link> link(new Link());
        link->server = server;
        _links.push_back(link);
    }
}

Ios6IceAgent::~Ios6IceAgent() {
    stop();
}

void Ios6IceAgent::start() {
    if (_started || _stopped) {
        return;
    }
    _started = true;
    syslog(LOG_NOTICE, "IOS6WEBRTC ice.agent.start links=%lu controlling=%d", (unsigned long)_links.size(), _controlling ? 1 : 0);
    for (size_t i = 0; i < _links.size(); ++i) {
        openLink(i);
    }
    failIfExhausted();
    scheduleTick();
}

void Ios6IceAgent::stop() {
    if (_stopped) {
        return;
    }
    _stopped = true;
    for (size_t i = 0; i < _links.size(); ++i) {
        closeLink(*_links[i]);
    }
    _callbacks = Callbacks();
}

void Ios6IceAgent::setRemoteParameters(const PeerIceParameters &parameters) {
    if (_stopped || parameters.ufrag.empty() || parameters.pwd.empty()) {
        return;
    }
    _remoteParameters = parameters;
    _credentials->setRemoteUfrag(parameters.ufrag);
    const double nowMs = NowMs();
    for (size_t i = 0; i < _pairs.size(); ++i) {
        if (!_pairs[i].dead && !_pairs[i].succeeded) {
            _pairs[i].nextSendMs = nowMs;
        }
    }
}

void Ios6IceAgent::addRemoteCandidate(const std::string &host, uint16_t port) {
    if (_stopped || host.empty() || port == 0) {
        return;
    }
    for (size_t i = 0; i < _remoteCandidates.size(); ++i) {
        if (_remoteCandidates[i].first == host && _remoteCandidates[i].second == port) {
            return;
        }
    }
    if (_remoteCandidates.size() >= kMaxRemoteCandidates) {
        return;
    }
    _remoteCandidates.push_back(std::make_pair(host, port));
    formPairs();
}

bool Ios6IceAgent::adoptRoute(const std::shared_ptr<Ios6RelayConnection> &relay, const std::string &peerHost, uint16_t peerPort, Route *route) {
    if (_stopped || !relay) {
        return false;
    }
    for (size_t i = 0; i < _links.size(); ++i) {
        if (!_links[i]->ready || _links[i]->relay != relay) {
            continue;
        }
        const int pairIndex = findPair(i, peerHost, peerPort);
        if (pairIndex < 0 || (!_pairs[pairIndex].peerChecked && !_pairs[pairIndex].succeeded)) {
            return false;
        }
        _selectedPair = pairIndex;
        _nominatingPair = -1;
        if (route != NULL) {
            *route = routeForPair((size_t)pairIndex);
        }
        syslog(LOG_NOTICE, "IOS6WEBRTC ice.agent.adopt link=%lu peer=%s:%u", (unsigned long)i, peerHost.c_str(), (unsigned int)peerPort);
        return true;
    }
    return false;
}

void Ios6IceAgent::releaseUnselectedLinks() {
    if (_stopped || _released || _selectedPair < 0) {
        return;
    }
    _released = true;
    const size_t selectedLink = _pairs[(size_t)_selectedPair].link;
    for (size_t i = 0; i < _links.size(); ++i) {
        if (i != selectedLink) {
            closeLink(*_links[i]);
        }
    }
}

void Ios6IceAgent::openRelay(const RtcServer &server, const Proxy *proxy, Opened *opened) {
    if (server.login == "reflector") {
        std::string error;
        const std::shared_ptr<Ios6TurnSocket> socket = Ios6TurnSocket::connect(server.host, server.port, server.isTcp, &error, Ios6TurnSocket::FramingReflector, proxy);
        if (socket) {
            uint32_t tag = 0;
            while (tag == 0) {
                tag = arc4random();
            }
            const std::shared_ptr<Ios6RelayConnection> relay = Ios6RelayConnection::reflector(socket, server.id, server.host, server.port, server.password, tag, &error);
            if (relay && relay->probe(&error)) {
                opened->ok = true;
                opened->socket = socket;
                opened->relay = relay;
                opened->candidateHost = relay->localHost();
                opened->candidatePort = relay->localPort();
            }
        }
        opened->error = error;
        return;
    }
    std::shared_ptr<Ios6TurnSocket> socket;
    const Ios6TurnProbeResult probe = Ios6TurnAllocateProbe(server, true, &socket, proxy);
    if (probe.ok && socket && !probe.relayHost.empty() && probe.relayPort != 0) {
        opened->ok = true;
        opened->socket = socket;
        opened->relay = Ios6RelayConnection::turn(socket);
        opened->realm = probe.realm;
        opened->nonce = probe.nonce;
        opened->candidateHost = probe.relayHost;
        opened->candidatePort = probe.relayPort;
        opened->lifetimeSeconds = probe.lifetimeSeconds;
    }
    opened->error = probe.error;
}

void Ios6IceAgent::openLink(size_t index) {
    Link &link = *_links[index];
    link.retryScheduled = false;
    if (_stopped || _released || link.ready || link.opening || link.attempts >= kLinkOpenAttempts) {
        return;
    }
    link.opening = true;
    ++link.attempts;
    const RtcServer server = link.server;
    const std::weak_ptr<Ios6IceAgent> weak(shared_from_this());
    rtc::Thread *thread = _thread;
    const std::shared_ptr<Proxy> proxy = _proxy;
    syslog(LOG_NOTICE, "IOS6WEBRTC ice.link.open index=%lu id=%u host=%s port=%u reflector=%d tcp=%d proxy=%d attempt=%d", (unsigned long)index, (unsigned int)server.id, server.host.c_str(), (unsigned int)server.port, server.login == "reflector" ? 1 : 0, server.isTcp ? 1 : 0, proxy ? 1 : 0, link.attempts);
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        const std::shared_ptr<Opened> opened(new Opened());
        Ios6IceAgent::openRelay(server, proxy.get(), opened.get());
        thread->PostTask([weak, index, opened]() {
            const std::shared_ptr<Ios6IceAgent> strong = weak.lock();
            if (strong) {
                strong->linkOpened(index, *opened);
            }
        });
    });
}

void Ios6IceAgent::scheduleReopen(size_t index) {
    Link &link = *_links[index];
    if (_stopped || _released || _selectedPair >= 0 || link.retryScheduled || link.attempts >= kLinkOpenAttempts) {
        return;
    }
    link.retryScheduled = true;
    const std::weak_ptr<Ios6IceAgent> weak(shared_from_this());
    _thread->PostDelayedTask([weak, index]() {
        const std::shared_ptr<Ios6IceAgent> strong = weak.lock();
        if (strong) {
            strong->openLink(index);
            strong->failIfExhausted();
        }
    }, webrtc::TimeDelta::Millis(kLinkRetryDelayMs));
}

void Ios6IceAgent::linkOpened(size_t index, const Opened &opened) {
    Link &link = *_links[index];
    link.opening = false;
    if (_stopped || _released) {
        if (opened.socket) {
            opened.socket->stop();
        }
        return;
    }
    if (!opened.ok) {
        syslog(LOG_NOTICE, "IOS6WEBRTC ice.link.open.fail index=%lu error=%s", (unsigned long)index, opened.error.c_str());
        scheduleReopen(index);
        failIfExhausted();
        return;
    }
    link.socket = opened.socket;
    link.relay = opened.relay;
    link.gate.reset(new Gate());
    link.realm = opened.realm;
    link.nonce = opened.nonce;
    link.candidateHost = opened.candidateHost;
    link.candidatePort = opened.candidatePort;
    link.lifetimeSeconds = opened.lifetimeSeconds;
    link.nextHelloMs = NowMs() + kReflectorHelloIntervalMs;
    link.ready = true;
    syslog(LOG_NOTICE, "IOS6WEBRTC ice.link.ready index=%lu reflector=%d tcp=%d candidate=%s:%u", (unsigned long)index, link.relay->isReflector() ? 1 : 0, link.server.isTcp ? 1 : 0, link.candidateHost.c_str(), (unsigned int)link.candidatePort);
    startReceiver(index);
    announceCandidate(index);
    if (!_stopped) {
        formPairs();
    }
}

void Ios6IceAgent::linkFailed(size_t index, const std::shared_ptr<Gate> &gate) {
    Link &link = *_links[index];
    if (_stopped || link.gate != gate) {
        return;
    }
    syslog(LOG_NOTICE, "IOS6WEBRTC ice.link.failed index=%lu", (unsigned long)index);
    const bool carriesRoute = _selectedPair >= 0 && _pairs[(size_t)_selectedPair].link == index;
    closeLink(link);
    for (size_t i = 0; i < _pairs.size(); ++i) {
        if (_pairs[i].link == index) {
            _pairs[i].dead = true;
        }
    }
    if (carriesRoute) {
        const std::function<void()> failed = _callbacks.failed;
        if (failed) {
            failed();
        }
        return;
    }
    if (_nominatingPair >= 0 && _pairs[(size_t)_nominatingPair].link == index) {
        _nominatingPair = -1;
    }
    scheduleReopen(index);
    failIfExhausted();
}

void Ios6IceAgent::closeLink(Link &link) {
    link.ready = false;
    if (link.gate) {
        link.gate->close();
    }
    if (link.socket) {
        link.socket->stop();
    }
}

void Ios6IceAgent::startReceiver(size_t index) {
    const std::shared_ptr<Link> link = _links[index];
    const std::shared_ptr<Ios6RelayConnection> relay = link->relay;
    const std::shared_ptr<Gate> gate = link->gate;
    const std::shared_ptr<Credentials> credentials = _credentials;
    const std::function<bool(const uint8_t *, size_t)> mediaDatagramReceived = _callbacks.mediaDatagramReceived;
    const std::weak_ptr<Ios6IceAgent> weak(shared_from_this());
    rtc::Thread *thread = _thread;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        const bool isTcp = relay->socket().isTcp();
        double transientErrorStartMs = 0.0;
        while (!gate->isClosed()) {
            std::string localUfrag;
            std::string localPassword;
            std::string remoteUfrag;
            credentials->read(&localUfrag, &localPassword, &remoteUfrag);
            const std::shared_ptr<Ios6RelayReceiveResult> received(new Ios6RelayReceiveResult(Ios6RelayReceivePacket(*relay, std::string(), 0, localUfrag, localPassword, remoteUfrag)));
            if (received->timeout) {
                continue;
            }
            if (!received->error.empty()) {
                if (gate->isClosed()) {
                    break;
                }
                if (!isTcp && ReceiveErrorIsTransient(received->errorCode)) {
                    const double nowMs = NowMs();
                    if (transientErrorStartMs <= 0.0) {
                        transientErrorStartMs = nowMs;
                    }
                    if (nowMs - transientErrorStartMs < kReceiverTransientErrorGraceMs) {
                        usleep(kReceiverRetryDelayUs);
                        continue;
                    }
                }
                syslog(LOG_NOTICE, "IOS6WEBRTC ice.link.recvError index=%lu errno=%d error=%s", (unsigned long)index, received->errorCode, received->error.c_str());
                thread->PostTask([weak, index, gate]() {
                    const std::shared_ptr<Ios6IceAgent> strong = weak.lock();
                    if (strong) {
                        strong->linkFailed(index, gate);
                    }
                });
                break;
            }
            transientErrorStartMs = 0.0;
            if (received->kind == Ios6RelayReceiveResult::KindInnerStun) {
                thread->PostTask([weak, index, gate, received]() {
                    const std::shared_ptr<Ios6IceAgent> strong = weak.lock();
                    if (strong) {
                        strong->handleStun(index, gate, *received);
                    }
                });
                continue;
            }
            if (received->kind != Ios6RelayReceiveResult::KindTransport || received->data.empty()) {
                continue;
            }
            if (mediaDatagramReceived && mediaDatagramReceived(&received->data[0], received->data.size())) {
                continue;
            }
            const std::shared_ptr<std::vector<uint8_t>> payload(new std::vector<uint8_t>());
            payload->swap(received->data);
            const std::string peerHost = received->peerHost;
            const uint16_t peerPort = received->peerPort;
            thread->PostTask([weak, index, gate, peerHost, peerPort, payload]() {
                const std::shared_ptr<Ios6IceAgent> strong = weak.lock();
                if (strong) {
                    strong->handleDatagram(index, gate, peerHost, peerPort, payload);
                }
            });
        }
    });
}

void Ios6IceAgent::handleStun(size_t index, const std::shared_ptr<Gate> &gate, const Ios6RelayReceiveResult &received) {
    if (_stopped || _links[index]->gate != gate || !_links[index]->ready) {
        return;
    }
    const double nowMs = NowMs();
    if (received.innerStunType == kStunBindingRequest) {
        if (!received.requestAccepted) {
            return;
        }
        int pairIndex = findPair(index, received.peerHost, received.peerPort);
        if (pairIndex < 0) {
            pairIndex = addPair(index, received.peerHost, received.peerPort);
        }
        if (pairIndex < 0) {
            return;
        }
        Pair &pair = _pairs[(size_t)pairIndex];
        pair.peerChecked = true;
        if (!_controlling && received.nominated) {
            pair.peerNominated = true;
        }
        if (!pair.succeeded) {
            const double triggeredMs = std::max(nowMs, pair.lastSendMs + kTriggeredCheckDelayMs);
            if (triggeredMs < pair.nextSendMs) {
                pair.nextSendMs = triggeredMs;
            }
        }
        evaluate(nowMs);
        return;
    }
    if (received.innerStunType != kStunBindingSuccess || _remoteParameters.pwd.empty()) {
        return;
    }
    for (size_t i = 0; i < _pairs.size(); ++i) {
        Pair &pair = _pairs[i];
        if (pair.dead || pair.link != index || pair.peerHost != received.peerHost || pair.peerPort != received.peerPort) {
            continue;
        }
        if (!Ios6IceIsBindingSuccess(received.stun, pair.transaction, _remoteParameters.pwd)) {
            continue;
        }
        if (pair.nominating) {
            pair.nominationAcknowledged = true;
        } else if (!pair.succeeded) {
            pair.succeeded = true;
            pair.succeededAtMs = nowMs;
            syslog(LOG_NOTICE, "IOS6WEBRTC ice.pair.succeeded link=%lu peer=%s:%u sends=%d", (unsigned long)index, pair.peerHost.c_str(), (unsigned int)pair.peerPort, pair.sends);
        }
        evaluate(nowMs);
        return;
    }
}

void Ios6IceAgent::handleDatagram(size_t index, const std::shared_ptr<Gate> &gate, const std::string &peerHost, uint16_t peerPort, const std::shared_ptr<std::vector<uint8_t>> &payload) {
    if (_stopped || _links[index]->gate != gate || !_links[index]->ready) {
        return;
    }
    const std::shared_ptr<Ios6RelayConnection> relay = _links[index]->relay;
    const std::function<void(const std::shared_ptr<Ios6RelayConnection> &, const std::string &, uint16_t, const std::shared_ptr<std::vector<uint8_t>> &)> datagramReceived = _callbacks.datagramReceived;
    if (datagramReceived) {
        datagramReceived(relay, peerHost, peerPort, payload);
    }
}

void Ios6IceAgent::announceCandidate(size_t index) {
    const Link &link = *_links[index];
    if (!_callbacks.candidateGathered || link.candidateHost.empty() || link.candidatePort == 0) {
        return;
    }
    const uint32_t typePreference = link.server.isTcp ? kRelayTypePreferenceTcp : kRelayTypePreferenceUdp;
    const uint32_t localPreference = 65535U - (uint32_t)std::min<size_t>(index, 65535);
    const uint32_t priority = (typePreference << 24) | (localPreference << 8) | 255U;
    char sdp[512];
    snprintf(sdp, sizeof(sdp), "candidate:%u 1 udp %u %s %u typ relay raddr 0.0.0.0 rport 0 generation 0 ufrag %s network-id 1", (unsigned int)(index + 1), (unsigned int)priority, link.candidateHost.c_str(), (unsigned int)link.candidatePort, _localParameters.ufrag.c_str());
    syslog(LOG_NOTICE, "IOS6WEBRTC ice.candidate.local index=%lu sdp=%s", (unsigned long)index, sdp);
    const std::function<void(const std::string &)> candidateGathered = _callbacks.candidateGathered;
    candidateGathered(sdp);
}

void Ios6IceAgent::formPairs() {
    for (size_t i = 0; i < _links.size(); ++i) {
        if (!_links[i]->ready) {
            continue;
        }
        for (size_t j = 0; j < _remoteCandidates.size(); ++j) {
            if (findPair(i, _remoteCandidates[j].first, _remoteCandidates[j].second) < 0) {
                addPair(i, _remoteCandidates[j].first, _remoteCandidates[j].second);
            }
        }
    }
}

int Ios6IceAgent::findPair(size_t link, const std::string &peerHost, uint16_t peerPort) const {
    for (size_t i = 0; i < _pairs.size(); ++i) {
        const Pair &pair = _pairs[i];
        if (!pair.dead && pair.link == link && pair.peerPort == peerPort && pair.peerHost == peerHost) {
            return (int)i;
        }
    }
    return -1;
}

int Ios6IceAgent::addPair(size_t link, const std::string &peerHost, uint16_t peerPort) {
    if (_pairs.size() >= kMaxPairs || !_links[link]->ready || !_links[link]->relay->acceptsPeer(peerHost, peerPort)) {
        return -1;
    }
    Pair pair;
    pair.link = link;
    pair.peerHost = peerHost;
    pair.peerPort = peerPort;
    Ios6IceMakeTransactionId(pair.transaction);
    pair.nextSendMs = NowMs();
    pair.retransmitMs = kRetransmitInitialMs;
    _pairs.push_back(pair);
    syslog(LOG_NOTICE, "IOS6WEBRTC ice.pair.add link=%lu peer=%s:%u pairs=%lu", (unsigned long)link, peerHost.c_str(), (unsigned int)peerPort, (unsigned long)_pairs.size());
    return (int)_pairs.size() - 1;
}

void Ios6IceAgent::sendCheck(Pair &pair, double nowMs) {
    Link &link = *_links[pair.link];
    if (!link.ready) {
        return;
    }
    if (!link.relay->isReflector() && pair.permissionSends < kPermissionSends && (pair.sends == 0 || pair.sends == 1 || pair.sends == 3)) {
        std::string error;
        Ios6TurnRefreshPermissionNoWait(*link.socket, link.server, link.realm, link.nonce, pair.peerHost, pair.peerPort, &error);
        ++pair.permissionSends;
    }
    const std::vector<uint8_t> request = Ios6IceMakeBindingRequest(pair.transaction, _localParameters.ufrag, _remoteParameters.ufrag, _remoteParameters.pwd, _tieBreaker, _controlling, pair.nominating);
    const std::vector<uint8_t> packet = link.relay->encodePacket(pair.peerHost, pair.peerPort, request);
    if (!packet.empty()) {
        link.socket->sendPacket(&packet[0], packet.size());
    }
    ++pair.sends;
    pair.lastSendMs = nowMs;
    pair.nextSendMs = nowMs + pair.retransmitMs;
    pair.retransmitMs = std::min(pair.retransmitMs * 2.0, kRetransmitMaxMs);
}

void Ios6IceAgent::beginNomination(size_t pairIndex, double nowMs) {
    Pair &pair = _pairs[pairIndex];
    _nominatingPair = (int)pairIndex;
    pair.nominating = true;
    pair.nominationAcknowledged = false;
    Ios6IceMakeTransactionId(pair.transaction);
    pair.sends = 0;
    pair.retransmitMs = kRetransmitInitialMs;
    syslog(LOG_NOTICE, "IOS6WEBRTC ice.pair.nominate link=%lu peer=%s:%u", (unsigned long)pair.link, pair.peerHost.c_str(), (unsigned int)pair.peerPort);
    sendCheck(pair, nowMs);
}

void Ios6IceAgent::evaluate(double nowMs) {
    if (_stopped || _selectedPair >= 0) {
        return;
    }
    if (_controlling) {
        if (_nominatingPair >= 0) {
            if (_pairs[(size_t)_nominatingPair].nominationAcknowledged) {
                selectRoute((size_t)_nominatingPair);
            }
            return;
        }
        int earliest = -1;
        for (size_t i = 0; i < _pairs.size(); ++i) {
            const Pair &pair = _pairs[i];
            if (pair.dead || !pair.succeeded) {
                continue;
            }
            if (earliest < 0 || pair.succeededAtMs < _pairs[(size_t)earliest].succeededAtMs) {
                earliest = (int)i;
            }
        }
        if (earliest >= 0) {
            beginNomination((size_t)earliest, nowMs);
        }
        return;
    }
    int nominated = -1;
    int settled = -1;
    for (size_t i = 0; i < _pairs.size(); ++i) {
        const Pair &pair = _pairs[i];
        if (pair.dead || !pair.succeeded) {
            continue;
        }
        if (pair.peerNominated && (nominated < 0 || pair.succeededAtMs < _pairs[(size_t)nominated].succeededAtMs)) {
            nominated = (int)i;
        }
        if (nowMs - pair.succeededAtMs >= kControlledSettleMs && (settled < 0 || pair.succeededAtMs < _pairs[(size_t)settled].succeededAtMs)) {
            settled = (int)i;
        }
    }
    if (nominated >= 0) {
        selectRoute((size_t)nominated);
    } else if (settled >= 0) {
        selectRoute((size_t)settled);
    }
}

void Ios6IceAgent::selectRoute(size_t pairIndex) {
    _selectedPair = (int)pairIndex;
    _nominatingPair = -1;
    const Route route = routeForPair(pairIndex);
    syslog(LOG_NOTICE, "IOS6WEBRTC ice.route.selected link=%lu peer=%s:%u controlling=%d", (unsigned long)_pairs[pairIndex].link, route.peerHost.c_str(), (unsigned int)route.peerPort, _controlling ? 1 : 0);
    const std::function<void(const Route &)> routeSelected = _callbacks.routeSelected;
    if (routeSelected) {
        routeSelected(route);
    }
}

Ios6IceAgent::Route Ios6IceAgent::routeForPair(size_t pairIndex) const {
    const Pair &pair = _pairs[pairIndex];
    const Link &link = *_links[pair.link];
    Route route;
    route.relay = link.relay;
    route.socket = link.socket;
    route.server = link.server;
    route.realm = link.realm;
    route.nonce = link.nonce;
    route.lifetimeSeconds = link.lifetimeSeconds;
    route.peerHost = pair.peerHost;
    route.peerPort = pair.peerPort;
    return route;
}

void Ios6IceAgent::failIfExhausted() {
    if (_stopped || _selectedPair >= 0) {
        return;
    }
    for (size_t i = 0; i < _links.size(); ++i) {
        const Link &link = *_links[i];
        if (link.ready || link.opening || link.retryScheduled) {
            return;
        }
    }
    syslog(LOG_NOTICE, "IOS6WEBRTC ice.agent.exhausted links=%lu", (unsigned long)_links.size());
    const std::function<void()> failed = _callbacks.failed;
    if (failed) {
        failed();
    }
}

void Ios6IceAgent::scheduleTick() {
    if (_stopped || _released || _tickScheduled) {
        return;
    }
    _tickScheduled = true;
    const std::weak_ptr<Ios6IceAgent> weak(shared_from_this());
    _thread->PostDelayedTask([weak]() {
        const std::shared_ptr<Ios6IceAgent> strong = weak.lock();
        if (strong) {
            strong->tick();
        }
    }, webrtc::TimeDelta::Millis(_selectedPair >= 0 ? kIdleTickIntervalMs : kTickIntervalMs));
}

void Ios6IceAgent::tick() {
    _tickScheduled = false;
    if (_stopped || _released) {
        return;
    }
    const double nowMs = NowMs();
    for (size_t i = 0; i < _links.size(); ++i) {
        Link &link = *_links[i];
        if (link.ready && link.relay->isReflector() && nowMs >= link.nextHelloMs) {
            std::string error;
            link.relay->sendHello(&error);
            link.nextHelloMs = nowMs + kReflectorHelloIntervalMs;
        }
    }
    if (_selectedPair < 0 && !_remoteParameters.ufrag.empty() && !_remoteParameters.pwd.empty()) {
        for (size_t i = 0; i < _pairs.size(); ++i) {
            Pair &pair = _pairs[i];
            if (pair.dead || nowMs < pair.nextSendMs) {
                continue;
            }
            if (pair.nominating ? !pair.nominationAcknowledged : !pair.succeeded) {
                sendCheck(pair, nowMs);
            }
        }
        evaluate(nowMs);
    }
    scheduleTick();
}

}
