#ifndef OG_TL_TLRPCCHANNELS_SEARCHFEED_DECLARED
#define OG_TL_TLRPCCHANNELS_SEARCHFEED_DECLARED

#import "TLMetaRpc.h"

#import "TL/TLMetaScheme.h"

@interface TLRPCchannels_searchFeed : TLMetaRpc

@property (assign, nonatomic) int32_t feed_id;
@property (retain, nonatomic) NSString *q;
@property (assign, nonatomic) int32_t offset_date;
@property (retain, nonatomic) TLInputPeer *offset_peer;
@property (assign, nonatomic) int32_t offset_id;
@property (assign, nonatomic) int32_t limit;

@end

#endif
