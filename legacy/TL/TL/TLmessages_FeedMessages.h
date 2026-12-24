#ifndef OG_TL_TLMESSAGES_FEEDMESSAGES_DECLARED
#define OG_TL_TLMESSAGES_FEEDMESSAGES_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLFeedPosition;

@interface TLmessages_FeedMessages : NSObject <TLObject>

@end

@interface TLmessages_FeedMessages$messages_feedMessagesNotModified : TLmessages_FeedMessages

@end

@interface TLmessages_FeedMessages$messages_feedMessagesMeta : TLmessages_FeedMessages

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLFeedPosition *max_position;
@property (retain, nonatomic) TLFeedPosition *min_position;
@property (retain, nonatomic) TLFeedPosition *read_max_position;
@property (retain, nonatomic) NSArray *messages;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;

@end

#endif
