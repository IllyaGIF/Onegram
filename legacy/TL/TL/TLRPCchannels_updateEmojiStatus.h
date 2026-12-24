#ifndef OG_TL_TLRPCCHANNELS_UPDATEEMOJISTATUS_DECLARED
#define OG_TL_TLRPCCHANNELS_UPDATEEMOJISTATUS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLEmojiStatus;
@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_updateEmojiStatus : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) TLEmojiStatus *emoji_status;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_updateEmojiStatus$channels_updateEmojiStatus : TLRPCchannels_updateEmojiStatus
@end

#endif
