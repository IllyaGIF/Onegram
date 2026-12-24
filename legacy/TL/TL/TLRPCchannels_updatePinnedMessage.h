#ifndef OG_TL_TLRPCCHANNELS_UPDATEPINNEDMESSAGE_DECLARED
#define OG_TL_TLRPCCHANNELS_UPDATEPINNEDMESSAGE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_updatePinnedMessage : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) int32_t n_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCchannels_updatePinnedMessage$channels_updatePinnedMessage : TLRPCchannels_updatePinnedMessage


@end

#endif
