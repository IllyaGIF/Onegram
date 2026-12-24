#ifndef OG_TL_TLRPCMESSAGES_CHECKCHATINVITE_DECLARED
#define OG_TL_TLRPCMESSAGES_CHECKCHATINVITE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLChatInvite;

@interface TLRPCmessages_checkChatInvite : TLMetaRpc
@property (retain, nonatomic) NSString *n_hash;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_checkChatInvite$messages_checkChatInvite : TLRPCmessages_checkChatInvite
@end

#endif
