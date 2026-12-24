#ifndef OG_TL_TLRPCMESSAGES_EDITEXPORTEDCHATINVITE_DECLARED
#define OG_TL_TLRPCMESSAGES_EDITEXPORTEDCHATINVITE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLmessages_ExportedChatInvite;

@interface TLRPCmessages_editExportedChatInvite : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) NSString *link;
@property (assign, nonatomic) int32_t expire_date;
@property (assign, nonatomic) int32_t usage_limit;
@property (assign, nonatomic) bool request_needed;
@property (retain, nonatomic) NSString *title;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_editExportedChatInvite$messages_editExportedChatInvite : TLRPCmessages_editExportedChatInvite
@end

#endif
