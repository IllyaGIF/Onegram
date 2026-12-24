#ifndef OG_TL_TLMESSAGES_FAVEDSTICKERS_DECLARED
#define OG_TL_TLMESSAGES_FAVEDSTICKERS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_FavedStickers : NSObject <TLObject>


@end

@interface TLmessages_FavedStickers$messages_favedStickersNotModified : TLmessages_FavedStickers
@end

@interface TLmessages_FavedStickers$messages_favedStickers : TLmessages_FavedStickers

@property (assign, nonatomic) int32_t n_hash;
@property (retain, nonatomic) NSArray *packs;
@property (retain, nonatomic) NSArray *stickers;

@end

#endif
