#ifndef OG_TL_TLFEEDBROADCASTS_DECLARED
#define OG_TL_TLFEEDBROADCASTS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLFeedBroadcasts : NSObject <TLObject>

@end

@interface TLFeedBroadcasts$feedBroadcasts : TLFeedBroadcasts

@property (assign, nonatomic) int32_t feed_id;
@property (retain, nonatomic) NSArray *channels;

@end

@interface TLFeedBroadcasts$feedBroadcastsUngrouped : TLFeedBroadcasts

@property (retain, nonatomic) NSArray *channels;

@end

#endif
