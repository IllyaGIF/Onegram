#ifndef OG_TL_TLRPCCHANNELS_INVITETOCHANNEL_DECLARED
#define OG_TL_TLRPCCHANNELS_INVITETOCHANNEL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_inviteToChannel : TLMetaRpc

@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) NSArray *users;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCchannels_inviteToChannel$channels_inviteToChannel : TLRPCchannels_inviteToChannel


@end

#endif
