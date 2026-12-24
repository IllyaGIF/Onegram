#ifndef OG_TL_TLMESSAGES_ALLSTICKERS_DECLARED
#define OG_TL_TLMESSAGES_ALLSTICKERS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_AllStickers : NSObject <TLObject>


@end

@interface TLmessages_AllStickers$messages_allStickersNotModified : TLmessages_AllStickers
@end

@interface TLmessages_AllStickers$messages_allStickers : TLmessages_AllStickers

@property (assign, nonatomic) int32_t n_hash;
@property (retain, nonatomic) NSArray *sets;

@end

#endif
