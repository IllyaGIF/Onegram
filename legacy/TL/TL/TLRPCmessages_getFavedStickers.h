#ifndef OG_TL_TLRPCMESSAGES_GETFAVEDSTICKERS_DECLARED
#define OG_TL_TLRPCMESSAGES_GETFAVEDSTICKERS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLmessages_FavedStickers;

@interface TLRPCmessages_getFavedStickers : TLMetaRpc

@property (assign, nonatomic) int32_t n_hash;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_getFavedStickers$messages_getFavedStickers : TLRPCmessages_getFavedStickers


@end

#endif
