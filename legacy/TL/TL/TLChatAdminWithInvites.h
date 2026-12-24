#ifndef OG_TL_TLCHATADMINWITHINVITES_DECLARED
#define OG_TL_TLCHATADMINWITHINVITES_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLChatAdminWithInvites : NSObject <TLObject>
@property (assign, nonatomic) int64_t admin_id;
@property (assign, nonatomic) int32_t invites_count;
@property (assign, nonatomic) int32_t revoked_invites_count;
@end

@interface TLChatAdminWithInvites$chatAdminWithInvites : TLChatAdminWithInvites
@end

#endif
