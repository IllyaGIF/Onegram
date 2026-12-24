#ifndef OG_TL_TLRPCMESSAGES_DELETECHATUSER_DECLARED
#define OG_TL_TLRPCMESSAGES_DELETECHATUSER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;
@class TLUpdates;

@interface TLRPCmessages_deleteChatUser : TLMetaRpc

@property (assign, nonatomic) int64_t chat_id;
@property (retain, nonatomic) TLInputUser *user_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_deleteChatUser$messages_deleteChatUser : TLRPCmessages_deleteChatUser


@end

#endif
