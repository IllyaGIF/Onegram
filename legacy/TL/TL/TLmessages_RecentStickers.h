#ifndef OG_TL_TLMESSAGES_RECENTSTICKERS_DECLARED
#define OG_TL_TLMESSAGES_RECENTSTICKERS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_RecentStickers : NSObject <TLObject>


@end

@interface TLmessages_RecentStickers$messages_recentStickersNotModified : TLmessages_RecentStickers
@end

@interface TLmessages_RecentStickers$messages_recentStickers : TLmessages_RecentStickers

@property (assign, nonatomic) int32_t n_hash;
@property (retain, nonatomic) NSArray *packs;
@property (retain, nonatomic) NSArray *stickers;
@property (retain, nonatomic) NSArray *dates;

@end

#endif
