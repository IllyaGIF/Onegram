#ifndef OG_TL_TLRPCMESSAGES_GETCOMMONCHATS_DECLARED
#define OG_TL_TLRPCMESSAGES_GETCOMMONCHATS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;
@class TLmessages_Chats;

@interface TLRPCmessages_getCommonChats : TLMetaRpc

@property (retain, nonatomic) TLInputUser *user_id;
@property (assign, nonatomic) int64_t max_id;
@property (assign, nonatomic) int32_t limit;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_getCommonChats$messages_getCommonChats : TLRPCmessages_getCommonChats


@end

#endif
