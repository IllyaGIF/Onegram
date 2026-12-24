#ifndef OG_TL_TLRPCCHANNELS_GETADMINLOGMETA_DECLARED
#define OG_TL_TLRPCCHANNELS_GETADMINLOGMETA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLChannelAdminLogEventsFilter;
@class TLchannels_AdminLogResults;

@interface TLRPCchannels_getAdminLogMeta : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) NSString *q;
@property (retain, nonatomic) TLChannelAdminLogEventsFilter *events_filter;
@property (retain, nonatomic) NSArray *admins;
@property (assign, nonatomic) int64_t max_id;
@property (assign, nonatomic) int64_t min_id;
@property (assign, nonatomic) int32_t limit;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCchannels_getAdminLogMeta$channels_getAdminLogMeta : TLRPCchannels_getAdminLogMeta


@end

#endif
