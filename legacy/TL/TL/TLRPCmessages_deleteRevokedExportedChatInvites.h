#ifndef OG_TL_TLRPCMESSAGES_DELETEREVOKEDEXPORTEDCHATINVITES_DECLARED
#define OG_TL_TLRPCMESSAGES_DELETEREVOKEDEXPORTEDCHATINVITES_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLInputUser;

@interface TLRPCmessages_deleteRevokedExportedChatInvites : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) TLInputUser *admin_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_deleteRevokedExportedChatInvites$messages_deleteRevokedExportedChatInvites : TLRPCmessages_deleteRevokedExportedChatInvites
@end

#endif
