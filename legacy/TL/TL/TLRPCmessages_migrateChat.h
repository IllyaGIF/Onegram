#ifndef OG_TL_TLRPCMESSAGES_MIGRATECHAT_DECLARED
#define OG_TL_TLRPCMESSAGES_MIGRATECHAT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLUpdates;

@interface TLRPCmessages_migrateChat : TLMetaRpc

@property (assign, nonatomic) int64_t chat_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_migrateChat$messages_migrateChat : TLRPCmessages_migrateChat


@end

#endif
