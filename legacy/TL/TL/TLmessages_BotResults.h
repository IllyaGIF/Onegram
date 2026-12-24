#ifndef OG_TL_TLMESSAGES_BOTRESULTS_DECLARED
#define OG_TL_TLMESSAGES_BOTRESULTS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInlineBotSwitchPM;

@interface TLmessages_BotResults : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t query_id;
@property (retain, nonatomic) NSString *next_offset;
@property (retain, nonatomic) TLInlineBotSwitchPM *switch_pm;
@property (retain, nonatomic) NSArray *results;
@property (assign, nonatomic) int32_t cache_time;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLmessages_BotResults$messages_botResultsMeta : TLmessages_BotResults


@end

#endif
