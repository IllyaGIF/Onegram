#ifndef OG_TL_TLRPCMESSAGES_GETFULLCHAT_DECLARED
#define OG_TL_TLRPCMESSAGES_GETFULLCHAT_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLmessages_ChatFull;

@interface TLRPCmessages_getFullChat : TLMetaRpc
@property (assign, nonatomic) int64_t chat_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_getFullChat$messages_getFullChat : TLRPCmessages_getFullChat
@end

#endif
