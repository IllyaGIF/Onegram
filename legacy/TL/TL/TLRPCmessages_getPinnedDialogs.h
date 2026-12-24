#ifndef OG_TL_TLRPCMESSAGES_GETPINNEDDIALOGS_DECLARED
#define OG_TL_TLRPCMESSAGES_GETPINNEDDIALOGS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLmessages_PeerDialogs;

@interface TLRPCmessages_getPinnedDialogs : TLMetaRpc

@property (assign, nonatomic) int32_t folder_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_getPinnedDialogs$messages_getPinnedDialogs : TLRPCmessages_getPinnedDialogs


@end

#endif
