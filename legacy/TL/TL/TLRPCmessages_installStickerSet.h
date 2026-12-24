#ifndef OG_TL_TLRPCMESSAGES_INSTALLSTICKERSET_DECLARED
#define OG_TL_TLRPCMESSAGES_INSTALLSTICKERSET_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputStickerSet;
@class TLmessages_StickerSetInstallResult;

@interface TLRPCmessages_installStickerSet : TLMetaRpc
@property (retain, nonatomic) TLInputStickerSet *stickerset;
@property (assign, nonatomic) bool archived;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_installStickerSet$messages_installStickerSet : TLRPCmessages_installStickerSet
@end

#endif
