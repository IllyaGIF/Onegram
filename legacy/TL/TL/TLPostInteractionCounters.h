#ifndef OG_TL_TLPOSTINTERACTIONCOUNTERS_DECLARED
#define OG_TL_TLPOSTINTERACTIONCOUNTERS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLPostInteractionCounters : NSObject <TLObject>
@end

@interface TLPostInteractionCounters$postInteractionCountersMessage : TLPostInteractionCounters
@property (assign, nonatomic) int32_t msg_id;
@property (assign, nonatomic) int32_t views;
@property (assign, nonatomic) int32_t forwards;
@property (assign, nonatomic) int32_t reactions;
@end

@interface TLPostInteractionCounters$postInteractionCountersStory : TLPostInteractionCounters
@property (assign, nonatomic) int32_t story_id;
@property (assign, nonatomic) int32_t views;
@property (assign, nonatomic) int32_t forwards;
@property (assign, nonatomic) int32_t reactions;
@end

#endif
