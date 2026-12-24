#import <Foundation/Foundation.h>
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGCallState.h"

@class TGCallTransportProfile;
@class TLPhoneCall$phoneCall;

@interface TGCallSignals : NSObject

+ (TGCallTransportProfile *)transportProfileForCall:(TLPhoneCall$phoneCall *)call;

+ (SSignal *)requestedOutgoingCallWithPeerId:(int64_t)peerId video:(bool)video;
+ (SSignal *)discardedCallWithCallId:(int64_t)callId accessHash:(int64_t)accessHash reason:(TGCallDiscardReason)reason duration:(int32_t)duration;
+ (SSignal *)receivedIncomingCallWithCallId:(int64_t)callId accessHash:(int64_t)accessHash date:(int32_t)date adminId:(int64_t)adminId participantId:(int64_t)participantId gAHash:(NSData *)gAHash;
+ (SSignal *)acceptedIncomingCallWithCallId:(int64_t)callId accessHash:(int64_t)accessHash dhConfig:(id)dhConfig bBytes:(NSData *)bBytes gBBytes:(NSData *)gBBytes gAHash:(NSData *)gAHash;
+ (SSignal *)confirmedCallWithCallId:(int64_t)callId accessHash:(int64_t)accessHash key:(NSData *)key gABytes:(NSData *)gABytes keyId:(int64_t)keyId;
+ (SSignal *)sendSignalingDataForCallId:(int64_t)callId accessHash:(int64_t)accessHash data:(NSData *)data;

+ (SSignal *)reportCallRatingWithCallId:(int64_t)callId accessHash:(int64_t)accessHash rating:(int32_t)rating comment:(NSString *)comment includeLogs:(bool)includeLogs;
+ (SSignal *)serverCallsConfig;
+ (SSignal *)saveCallDebug:(int64_t)callId accessHash:(int64_t)accessHash data:(NSString *)data;

@end

extern const int32_t TGCallMaxLayer;
extern const int32_t TGCallFallbackMaxLayer;
