#ifndef OG_TL_TLMESSAGES_BOTCALLBACKANSWER_DECLARED
#define OG_TL_TLMESSAGES_BOTCALLBACKANSWER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_BotCallbackAnswer : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *message;
@property (retain, nonatomic) NSString *url;
@property (assign, nonatomic) int32_t cache_time;

@end

@interface TLmessages_BotCallbackAnswer$messages_botCallbackAnswerMeta : TLmessages_BotCallbackAnswer


@end

#endif
