#ifndef OG_TL_TLMESSAGES_STICKERSET_DECLARED
#define OG_TL_TLMESSAGES_STICKERSET_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLStickerSet;

@interface TLmessages_StickerSet : NSObject <TLObject>

@property (retain, nonatomic) TLStickerSet *set;
@property (retain, nonatomic) NSArray *packs;
@property (retain, nonatomic) NSArray *documents;

@end

@interface TLmessages_StickerSet$messages_stickerSet : TLmessages_StickerSet


@end

#endif
