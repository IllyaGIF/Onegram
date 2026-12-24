#ifndef OG_TL_TLRPCMESSAGES_ADDCHATUSER_DECLARED
#define OG_TL_TLRPCMESSAGES_ADDCHATUSER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;
@class TLUpdates;

@interface TLRPCmessages_addChatUser : TLMetaRpc

@property (assign, nonatomic) int64_t chat_id;
@property (retain, nonatomic) TLInputUser *user_id;
@property (assign, nonatomic) int32_t fwd_limit;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_addChatUser$messages_addChatUser : TLRPCmessages_addChatUser


@end

#endif
