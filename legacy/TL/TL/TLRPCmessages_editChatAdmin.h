#ifndef OG_TL_TLRPCMESSAGES_EDITCHATADMIN_DECLARED
#define OG_TL_TLRPCMESSAGES_EDITCHATADMIN_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;

@interface TLRPCmessages_editChatAdmin : TLMetaRpc

@property (assign, nonatomic) int64_t chat_id;
@property (retain, nonatomic) TLInputUser *user_id;
@property (assign, nonatomic) bool is_admin;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_editChatAdmin$messages_editChatAdmin : TLRPCmessages_editChatAdmin


@end

#endif
