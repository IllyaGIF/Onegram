#ifndef OG_TL_TLRPCCHANNELS_GETPARTICIPANTS_DECLARED
#define OG_TL_TLRPCCHANNELS_GETPARTICIPANTS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLChannelParticipantsFilter;
@class TLchannels_ChannelParticipants;

@interface TLRPCchannels_getParticipants : TLMetaRpc

@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) TLChannelParticipantsFilter *filter;
@property (assign, nonatomic) int32_t offset;
@property (assign, nonatomic) int32_t limit;
@property (assign, nonatomic) int64_t n_hash;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCchannels_getParticipants$channels_getParticipants : TLRPCchannels_getParticipants


@end

#endif
