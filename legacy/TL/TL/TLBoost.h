#ifndef OG_TL_TLBOOST_DECLARED
#define OG_TL_TLBOOST_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLBoost : NSObject <TLObject>
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *n_id;
@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int32_t giveaway_msg_id;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int32_t expires;
@property (retain, nonatomic) NSString *used_gift_slug;
@property (assign, nonatomic) int32_t multiplier;
@property (assign, nonatomic) int64_t stars;
@end

@interface TLBoost$boost : TLBoost
@end

#endif
