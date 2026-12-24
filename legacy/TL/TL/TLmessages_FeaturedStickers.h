#ifndef OG_TL_TLMESSAGES_FEATUREDSTICKERS_DECLARED
#define OG_TL_TLMESSAGES_FEATUREDSTICKERS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_FeaturedStickers : NSObject <TLObject>


@end

@interface TLmessages_FeaturedStickers$messages_featuredStickersNotModified : TLmessages_FeaturedStickers


@end

@interface TLmessages_FeaturedStickers$messages_featuredStickers : TLmessages_FeaturedStickers

@property (assign, nonatomic) int32_t n_hash;
@property (retain, nonatomic) NSArray *sets;
@property (retain, nonatomic) NSArray *unread;

@end

#endif
