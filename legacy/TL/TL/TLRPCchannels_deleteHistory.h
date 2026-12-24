#ifndef OG_TL_TLRPCCHANNELS_DELETEHISTORY_DECLARED
#define OG_TL_TLRPCCHANNELS_DELETEHISTORY_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;

@interface TLRPCchannels_deleteHistory : TLMetaRpc

@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) int32_t max_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCchannels_deleteHistory$channels_deleteHistory : TLRPCchannels_deleteHistory


@end

#endif
