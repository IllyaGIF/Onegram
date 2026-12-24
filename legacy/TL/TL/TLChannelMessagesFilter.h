#ifndef OG_TL_TLCHANNELMESSAGESFILTER_DECLARED
#define OG_TL_TLCHANNELMESSAGESFILTER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLChannelMessagesFilter : NSObject <TLObject>


@end

@interface TLChannelMessagesFilter$channelMessagesFilterEmpty : TLChannelMessagesFilter
@end

@interface TLChannelMessagesFilter$channelMessagesFilter : TLChannelMessagesFilter
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSArray *ranges;
@end

@interface TLChannelMessagesFilter$channelMessagesFilterCollapsed : TLChannelMessagesFilter


@end

#endif
