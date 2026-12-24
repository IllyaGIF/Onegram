#ifndef OG_TL_TLRPCCHANNELS_UPDATECOLOR_DECLARED
#define OG_TL_TLRPCCHANNELS_UPDATECOLOR_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_updateColor : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) int32_t color;
@property (assign, nonatomic) int64_t background_emoji_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_updateColor$channels_updateColor : TLRPCchannels_updateColor
@end

#endif
