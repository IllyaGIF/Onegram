#ifndef OG_TL_TLCHATBANNEDRIGHTS_DECLARED
#define OG_TL_TLCHATBANNEDRIGHTS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLChatBannedRights : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t until_date;

@end

@interface TLChatBannedRights$chatBannedRights : TLChatBannedRights
@end

#endif
