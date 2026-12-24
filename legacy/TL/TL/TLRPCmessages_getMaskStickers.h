#ifndef OG_TL_TLRPCMESSAGES_GETMASKSTICKERS_DECLARED
#define OG_TL_TLRPCMESSAGES_GETMASKSTICKERS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLmessages_AllStickers;

@interface TLRPCmessages_getMaskStickers : TLMetaRpc

@property (assign, nonatomic) int32_t n_hash;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_getMaskStickers$messages_getMaskStickers : TLRPCmessages_getMaskStickers


@end

#endif
