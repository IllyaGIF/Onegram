#ifndef OG_TL_TLCHANNELADMINRIGHTS_DECLARED
#define OG_TL_TLCHANNELADMINRIGHTS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLChannelAdminRights : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;

@end

@interface TLChannelAdminRights$channelAdminRights : TLChannelAdminRights


@end

#endif
