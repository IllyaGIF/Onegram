#ifndef OG_TL_TLRPCUPDATES_GETCHANNELDIFFERENCE_DECLARED
#define OG_TL_TLRPCUPDATES_GETCHANNELDIFFERENCE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLChannelMessagesFilter;
@class TLupdates_ChannelDifference;

@interface TLRPCupdates_getChannelDifference : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) TLChannelMessagesFilter *filter;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t limit;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCupdates_getChannelDifference$updates_getChannelDifference : TLRPCupdates_getChannelDifference


@end

#endif
