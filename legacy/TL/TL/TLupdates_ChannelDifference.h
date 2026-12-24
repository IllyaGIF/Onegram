#ifndef OG_TL_TLUPDATES_CHANNELDIFFERENCE_DECLARED
#define OG_TL_TLUPDATES_CHANNELDIFFERENCE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLupdates_ChannelDifference : NSObject <TLObject>


@end

@interface TLupdates_ChannelDifference$updates_channelDifferenceMeta : TLupdates_ChannelDifference


@end

@interface TLupdates_ChannelDifference$updates_channelDifferenceTooLongMeta : TLupdates_ChannelDifference

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t timeout;
@property (assign, nonatomic) int32_t top_message;
@property (assign, nonatomic) int32_t read_inbox_max_id;
@property (assign, nonatomic) int32_t read_outbox_max_id;
@property (assign, nonatomic) int32_t unread_count;
@property (assign, nonatomic) int32_t unread_mentions_count;
@property (retain, nonatomic) NSArray *messages;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;

@end

#endif
