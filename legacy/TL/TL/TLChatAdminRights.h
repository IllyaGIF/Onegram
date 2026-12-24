#ifndef OG_TL_TLCHATADMINRIGHTS_DECLARED
#define OG_TL_TLCHATADMINRIGHTS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLChatAdminRights : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;

@end

@interface TLChatAdminRights$chatAdminRights : TLChatAdminRights
@end

#endif
