#ifndef OG_TL_TLRPCMESSAGES_TOGGLENOFORWARDS_DECLARED
#define OG_TL_TLRPCMESSAGES_TOGGLENOFORWARDS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLUpdates;

@interface TLRPCmessages_toggleNoForwards : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) bool enabled;
@property (assign, nonatomic) int32_t request_msg_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_toggleNoForwards$messages_toggleNoForwards : TLRPCmessages_toggleNoForwards
@end

#endif
