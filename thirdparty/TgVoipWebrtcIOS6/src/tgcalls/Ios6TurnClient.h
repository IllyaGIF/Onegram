#ifndef TGCALLS_IOS6_TURN_CLIENT_H
#define TGCALLS_IOS6_TURN_CLIENT_H

#include "Instance.h"
#include "Ios6TurnSocket.h"
#include "Ios6RelayConnection.h"

#include <stdint.h>
#include <string>
#include <vector>

namespace tgcalls {

struct Ios6TurnProbeResult {
    bool ok;
    int errorCode;

    std::string error;
    std::string realm;
    std::string nonce;

    std::string relayHost;
    uint16_t relayPort;
    uint32_t lifetimeSeconds;

    Ios6TurnProbeResult()
    : ok(false),
      errorCode(0),
      relayPort(0),
      lifetimeSeconds(0) {
    }
};

Ios6TurnProbeResult Ios6TurnAllocateProbe(
    const RtcServer &server,
    bool keepSocket = false,
    std::shared_ptr<Ios6TurnSocket> *outSocket = NULL,
    const Proxy *proxy = NULL
);

bool Ios6TurnRefreshAllocationNoWait(
    Ios6TurnSocket &socket,
    const RtcServer &server,
    const std::string &realm,
    const std::string &nonce,
    uint32_t requestedLifetimeSeconds,
    std::string *error
);

bool Ios6TurnRefreshPermissionNoWait(
    Ios6TurnSocket &socket,
    const RtcServer &server,
    const std::string &realm,
    const std::string &nonce,
    const std::string &peerHost,
    uint16_t peerPort,
    std::string *error
);

struct Ios6RelayReceiveResult {
    enum Kind {
        KindNone = 0,
        KindTransport = 1,
        KindInnerStun = 2,
        KindOther = 3
    };

    Kind kind;
    bool timeout;

    std::string error;
    int errorCode;
    std::string peerHost;
    uint16_t peerPort;

    uint16_t innerStunType;
    bool requestAccepted;
    bool nominated;

    std::vector<uint8_t> stun;

    std::vector<uint8_t> data;

    Ios6RelayReceiveResult()
    : kind(KindNone),
      timeout(false),
      errorCode(0),
      peerPort(0),
      innerStunType(0),
      requestAccepted(false),
      nominated(false) {
    }
};

Ios6RelayReceiveResult Ios6RelayReceivePacket(
    Ios6RelayConnection &relay,
    const std::string &selectedPeerHost,
    uint16_t selectedPeerPort,
    const std::string &localUfrag,
    const std::string &localPassword,
    const std::string &remoteUfrag
);

bool Ios6RelaySendData(
    Ios6RelayConnection &relay,
    const std::string &peerHost,
    uint16_t peerPort,
    const uint8_t *data,
    size_t size,
    std::string *error
);

void Ios6IceMakeTransactionId(
    uint8_t transaction[12]
);

std::vector<uint8_t> Ios6IceMakeBindingRequest(
    const uint8_t transaction[12],
    const std::string &localUfrag,
    const std::string &remoteUfrag,
    const std::string &remotePassword,
    uint64_t tieBreaker,
    bool controlling,
    bool useCandidate
);

bool Ios6IceIsBindingSuccess(
    const std::vector<uint8_t> &message,
    const uint8_t transaction[12],
    const std::string &remotePassword
);

}

#endif
