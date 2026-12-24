#ifndef OG_TL_TLRPCPHONE_TOGGLEGROUPCALLSTARTSUBSCRIPTION_DECLARED
#define OG_TL_TLRPCPHONE_TOGGLEGROUPCALLSTARTSUBSCRIPTION_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGroupCall;
@class TLUpdates;

@interface TLRPCphone_toggleGroupCallStartSubscription : TLMetaRpc
@property (retain, nonatomic) TLInputGroupCall *call;
@property (assign, nonatomic) bool subscribed;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_toggleGroupCallStartSubscription$phone_toggleGroupCallStartSubscription : TLRPCphone_toggleGroupCallStartSubscription
@end

#endif
