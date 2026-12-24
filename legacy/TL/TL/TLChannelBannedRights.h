#ifndef OG_TL_TLCHANNELBANNEDRIGHTS_DECLARED
#define OG_TL_TLCHANNELBANNEDRIGHTS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLChannelBannedRights : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t until_date;

@end

@interface TLChannelBannedRights$channelBannedRights : TLChannelBannedRights


@end

#endif
