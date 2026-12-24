#ifndef OG_TL_TLRPCMESSAGES_DELETEEXPORTEDCHATINVITE_DECLARED
#define OG_TL_TLRPCMESSAGES_DELETEEXPORTEDCHATINVITE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;

@interface TLRPCmessages_deleteExportedChatInvite : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) NSString *link;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_deleteExportedChatInvite$messages_deleteExportedChatInvite : TLRPCmessages_deleteExportedChatInvite
@end

#endif
