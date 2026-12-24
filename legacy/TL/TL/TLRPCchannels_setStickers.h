#ifndef OG_TL_TLRPCCHANNELS_SETSTICKERS_DECLARED
#define OG_TL_TLRPCCHANNELS_SETSTICKERS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLInputStickerSet;

@interface TLRPCchannels_setStickers : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) TLInputStickerSet *stickerset;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_setStickers$channels_setStickers : TLRPCchannels_setStickers
@end

#endif
