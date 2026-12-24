#ifndef OG_TL_TLCHANNELADMINLOGEVENTSFILTER_DECLARED
#define OG_TL_TLCHANNELADMINLOGEVENTSFILTER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLChannelAdminLogEventsFilter : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;

@end

@interface TLChannelAdminLogEventsFilter$channelAdminLogEventsFilter : TLChannelAdminLogEventsFilter
@end

#endif
