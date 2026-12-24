#ifndef OG_TL_TLRPCMESSAGES_GETEXPORTEDCHATINVITE_DECLARED
#define OG_TL_TLRPCMESSAGES_GETEXPORTEDCHATINVITE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLmessages_ExportedChatInvite;

@interface TLRPCmessages_getExportedChatInvite : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) NSString *link;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_getExportedChatInvite$messages_getExportedChatInvite : TLRPCmessages_getExportedChatInvite
@end

#endif
