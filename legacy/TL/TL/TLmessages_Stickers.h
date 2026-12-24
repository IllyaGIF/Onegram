#ifndef OG_TL_TLMESSAGES_STICKERS_DECLARED
#define OG_TL_TLMESSAGES_STICKERS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_Stickers : NSObject <TLObject>


@end

@interface TLmessages_Stickers$messages_stickersNotModified : TLmessages_Stickers
@end

@interface TLmessages_Stickers$messages_stickers : TLmessages_Stickers

@property (assign, nonatomic) int32_t n_hash;
@property (retain, nonatomic) NSArray *stickers;

@end

#endif
