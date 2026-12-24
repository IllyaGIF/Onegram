#ifndef OG_TL_TLMESSAGES_EXPORTEDCHATINVITE_DECLARED
#define OG_TL_TLMESSAGES_EXPORTEDCHATINVITE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLExportedChatInvite;

@interface TLmessages_ExportedChatInvite : NSObject <TLObject>
@end

@interface TLmessages_ExportedChatInvite$messages_exportedChatInvite : TLmessages_ExportedChatInvite
@property (retain, nonatomic) TLExportedChatInvite *invite;
@property (retain, nonatomic) NSArray *users;
@end

@interface TLmessages_ExportedChatInvite$messages_exportedChatInviteReplaced : TLmessages_ExportedChatInvite
@property (retain, nonatomic) TLExportedChatInvite *invite;
@property (retain, nonatomic) TLExportedChatInvite *n_new_invite;
@property (retain, nonatomic) NSArray *users;
@end

#endif
