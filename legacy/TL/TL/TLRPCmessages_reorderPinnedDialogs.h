#ifndef OG_TL_TLRPCMESSAGES_REORDERPINNEDDIALOGS_DECLARED
#define OG_TL_TLRPCMESSAGES_REORDERPINNEDDIALOGS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCmessages_reorderPinnedDialogs : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSArray *order;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_reorderPinnedDialogs$messages_reorderPinnedDialogs : TLRPCmessages_reorderPinnedDialogs


@end

#endif
