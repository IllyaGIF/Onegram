#ifndef OG_TL_TLRPCMESSAGES_GETEXPORTEDCHATINVITES_DECLARED
#define OG_TL_TLRPCMESSAGES_GETEXPORTEDCHATINVITES_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLInputUser;
@class TLmessages_ExportedChatInvites;

@interface TLRPCmessages_getExportedChatInvites : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) TLInputUser *admin_id;
@property (assign, nonatomic) int32_t offset_date;
@property (retain, nonatomic) NSString *offset_link;
@property (assign, nonatomic) int32_t limit;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_getExportedChatInvites$messages_getExportedChatInvites : TLRPCmessages_getExportedChatInvites
@end

#endif
