#ifndef OG_TL_TLMESSAGES_EXPORTEDCHATINVITES_DECLARED
#define OG_TL_TLMESSAGES_EXPORTEDCHATINVITES_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLmessages_ExportedChatInvites : NSObject <TLObject>
@property (assign, nonatomic) int32_t count;
@property (retain, nonatomic) NSArray *invites;
@property (retain, nonatomic) NSArray *users;
@end

@interface TLmessages_ExportedChatInvites$messages_exportedChatInvites : TLmessages_ExportedChatInvites
@end

#endif
