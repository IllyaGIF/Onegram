#ifndef OG_TL_TLRPCCHANNELS_TOGGLEJOINTOSEND_DECLARED
#define OG_TL_TLRPCCHANNELS_TOGGLEJOINTOSEND_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_toggleJoinToSend : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) bool enabled;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_toggleJoinToSend$channels_toggleJoinToSend : TLRPCchannels_toggleJoinToSend
@end

#endif
