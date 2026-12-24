#ifndef OG_TL_TLGROUPCALLSTREAMCHANNEL_DECLARED
#define OG_TL_TLGROUPCALLSTREAMCHANNEL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLGroupCallStreamChannel : NSObject <TLObject>
@property (assign, nonatomic) int32_t channel;
@property (assign, nonatomic) int32_t scale;
@property (assign, nonatomic) int64_t last_timestamp_ms;
@end

@interface TLGroupCallStreamChannel$groupCallStreamChannel : TLGroupCallStreamChannel
@end

#endif
