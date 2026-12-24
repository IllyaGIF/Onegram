#ifndef OG_TL_TLRPCMESSAGES_UNINSTALLSTICKERSET_DECLARED
#define OG_TL_TLRPCMESSAGES_UNINSTALLSTICKERSET_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputStickerSet;

@interface TLRPCmessages_uninstallStickerSet : TLMetaRpc
@property (retain, nonatomic) TLInputStickerSet *stickerset;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_uninstallStickerSet$messages_uninstallStickerSet : TLRPCmessages_uninstallStickerSet
@end

#endif
