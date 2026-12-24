#ifndef OG_TL_TLRPCMESSAGES_TOGGLECHATADMINS_DECLARED
#define OG_TL_TLRPCMESSAGES_TOGGLECHATADMINS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLUpdates;

@interface TLRPCmessages_toggleChatAdmins : TLMetaRpc

@property (assign, nonatomic) int64_t chat_id;
@property (assign, nonatomic) bool enabled;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_toggleChatAdmins$messages_toggleChatAdmins : TLRPCmessages_toggleChatAdmins


@end

#endif
