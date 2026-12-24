#ifndef OG_TL_TLRPCCHANNELS_TOGGLEJOINREQUEST_DECLARED
#define OG_TL_TLRPCCHANNELS_TOGGLEJOINREQUEST_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLInputUser;
@class TLUpdates;

@interface TLRPCchannels_toggleJoinRequest : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) bool enabled;
@property (retain, nonatomic) TLInputUser *guard_bot;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_toggleJoinRequest$channels_toggleJoinRequest : TLRPCchannels_toggleJoinRequest
@end

#endif
