#ifndef OG_TL_TLRPCMESSAGES_DEACTIVATECHAT_DECLARED
#define OG_TL_TLRPCMESSAGES_DEACTIVATECHAT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLUpdates;

@interface TLRPCmessages_deactivateChat : TLMetaRpc

@property (assign, nonatomic) int64_t chat_id;
@property (assign, nonatomic) bool enabled;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_deactivateChat$messages_deactivateChat : TLRPCmessages_deactivateChat


@end

#endif
