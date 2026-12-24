#ifndef TGCALLS_IOS6_ICE_AGENT_H
#define TGCALLS_IOS6_ICE_AGENT_H

#include "rtc_base/thread.h"

#include "Instance.h"
#include "Message.h"
#include "Ios6RelayConnection.h"
#include "Ios6TurnSocket.h"

#include <functional>
#include <memory>
#include <pthread.h>
#include <stdint.h>
#include <string>
#include <vector>

namespace tgcalls {

struct Ios6RelayReceiveResult;

class Ios6IceAgent : public std::enable_shared_from_this<Ios6IceAgent> {
public:
    struct Route {
        std::shared_ptr<Ios6RelayConnection> relay;
        std::shared_ptr<Ios6TurnSocket> socket;
        RtcServer server;
        std::string realm;
        std::string nonce;
        uint32_t lifetimeSeconds = 0;
        std::string peerHost;
        uint16_t peerPort = 0;
    };

    struct Callbacks {
        std::function<void(const std::string &sdp)> candidateGathered;
        std::function<void(const Route &route)> routeSelected;
        std::function<void(const std::shared_ptr<Ios6RelayConnection> &relay, const std::string &peerHost, uint16_t peerPort, const std::shared_ptr<std::vector<uint8_t>> &payload)> datagramReceived;
        std::function<bool(const uint8_t *data, size_t size)> mediaDatagramReceived;
        std::function<void()> failed;
    };

    Ios6IceAgent(rtc::Thread *thread, bool controlling, bool enableTCP, const std::vector<RtcServer> &servers, const PeerIceParameters &localParameters, uint64_t tieBreaker, const Proxy *proxy, const Callbacks &callbacks);
    ~Ios6IceAgent();

    void start();
    void stop();
    void setRemoteParameters(const PeerIceParameters &parameters);
    void addRemoteCandidate(const std::string &host, uint16_t port);
    bool adoptRoute(const std::shared_ptr<Ios6RelayConnection> &relay, const std::string &peerHost, uint16_t peerPort, Route *route);
    void releaseUnselectedLinks();

private:
    class Gate {
    public:
        Gate();
        ~Gate();

        void close();
        bool isClosed();

    private:
        Gate(const Gate &) = delete;
        Gate &operator=(const Gate &) = delete;

        pthread_mutex_t _mutex;
        bool _closed;
    };

    class Credentials {
    public:
        Credentials(const std::string &localUfrag, const std::string &localPassword);
        ~Credentials();

        void setRemoteUfrag(const std::string &remoteUfrag);
        void read(std::string *localUfrag, std::string *localPassword, std::string *remoteUfrag);

    private:
        Credentials(const Credentials &) = delete;
        Credentials &operator=(const Credentials &) = delete;

        pthread_mutex_t _mutex;
        std::string _localUfrag;
        std::string _localPassword;
        std::string _remoteUfrag;
    };

    struct Link {
        RtcServer server;
        std::shared_ptr<Ios6TurnSocket> socket;
        std::shared_ptr<Ios6RelayConnection> relay;
        std::shared_ptr<Gate> gate;
        std::string realm;
        std::string nonce;
        std::string candidateHost;
        uint16_t candidatePort = 0;
        uint32_t lifetimeSeconds = 0;
        int attempts = 0;
        bool opening = false;
        bool retryScheduled = false;
        bool ready = false;
        double nextHelloMs = 0.0;
    };

    struct Pair {
        size_t link = 0;
        std::string peerHost;
        uint16_t peerPort = 0;
        uint8_t transaction[12];
        double nextSendMs = 0.0;
        double lastSendMs = 0.0;
        double retransmitMs = 0.0;
        double succeededAtMs = 0.0;
        int sends = 0;
        int permissionSends = 0;
        bool dead = false;
        bool succeeded = false;
        bool peerChecked = false;
        bool peerNominated = false;
        bool nominating = false;
        bool nominationAcknowledged = false;
    };

    struct Opened;

    static void openRelay(const RtcServer &server, const Proxy *proxy, Opened *opened);

    void openLink(size_t index);
    void scheduleReopen(size_t index);
    void linkOpened(size_t index, const Opened &opened);
    void linkFailed(size_t index, const std::shared_ptr<Gate> &gate);
    void closeLink(Link &link);
    void startReceiver(size_t index);
    void handleStun(size_t index, const std::shared_ptr<Gate> &gate, const Ios6RelayReceiveResult &received);
    void handleDatagram(size_t index, const std::shared_ptr<Gate> &gate, const std::string &peerHost, uint16_t peerPort, const std::shared_ptr<std::vector<uint8_t>> &payload);
    void announceCandidate(size_t index);
    void formPairs();
    int findPair(size_t link, const std::string &peerHost, uint16_t peerPort) const;
    int addPair(size_t link, const std::string &peerHost, uint16_t peerPort);
    void sendCheck(Pair &pair, double nowMs);
    void beginNomination(size_t pairIndex, double nowMs);
    void evaluate(double nowMs);
    void selectRoute(size_t pairIndex);
    Route routeForPair(size_t pairIndex) const;
    void failIfExhausted();
    void scheduleTick();
    void tick();

    rtc::Thread *_thread;
    bool _controlling;
    PeerIceParameters _localParameters;
    PeerIceParameters _remoteParameters;
    uint64_t _tieBreaker;
    std::shared_ptr<Proxy> _proxy;
    Callbacks _callbacks;
    std::shared_ptr<Credentials> _credentials;
    std::vector<std::shared_ptr<Link>> _links;
    std::vector<Pair> _pairs;
    std::vector<std::pair<std::string, uint16_t>> _remoteCandidates;
    int _nominatingPair = -1;
    int _selectedPair = -1;
    bool _started = false;
    bool _stopped = false;
    bool _released = false;
    bool _tickScheduled = false;
};

}

#endif
