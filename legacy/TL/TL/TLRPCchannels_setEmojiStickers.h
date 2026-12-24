#ifndef OG_TL_TLRPCCHANNELS_SETEMOJISTICKERS_DECLARED
#define OG_TL_TLRPCCHANNELS_SETEMOJISTICKERS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLInputStickerSet;

@interface TLRPCchannels_setEmojiStickers : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) TLInputStickerSet *stickerset;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_setEmojiStickers$channels_setEmojiStickers : TLRPCchannels_setEmojiStickers
@end

#endif
