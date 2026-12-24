#ifndef OG_TL_TLMESSAGES_FOUNDSTICKERSETS_DECLARED
#define OG_TL_TLMESSAGES_FOUNDSTICKERSETS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_FoundStickerSets : NSObject <TLObject>


@end

@interface TLmessages_FoundStickerSets$messages_foundStickerSets : TLmessages_FoundStickerSets

@property (assign, nonatomic) int32_t n_hash;
@property (retain, nonatomic) NSArray *sets;

@end

#endif
