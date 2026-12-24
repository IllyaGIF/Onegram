#ifndef OG_TL_TLRPCCHANNELS_CREATECHANNEL_DECLARED
#define OG_TL_TLRPCCHANNELS_CREATECHANNEL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLUpdates;

@interface TLRPCchannels_createChannel : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *title;
@property (retain, nonatomic) NSString *about;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCchannels_createChannel$channels_createChannel : TLRPCchannels_createChannel


@end

#endif
