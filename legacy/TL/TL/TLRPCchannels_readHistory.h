#ifndef OG_TL_TLRPCCHANNELS_READHISTORY_DECLARED
#define OG_TL_TLRPCCHANNELS_READHISTORY_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;

@interface TLRPCchannels_readHistory : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) int32_t max_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_readHistory$channels_readHistory : TLRPCchannels_readHistory
@end

#endif
