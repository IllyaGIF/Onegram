#ifndef OG_TL_TLPREPAIDGIVEAWAY_DECLARED
#define OG_TL_TLPREPAIDGIVEAWAY_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLPrepaidGiveaway : NSObject <TLObject>
@end

@interface TLPrepaidGiveaway$prepaidGiveaway : TLPrepaidGiveaway
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int32_t months;
@property (assign, nonatomic) int32_t quantity;
@property (assign, nonatomic) int32_t date;
@end

@interface TLPrepaidGiveaway$prepaidStarsGiveaway : TLPrepaidGiveaway
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t stars;
@property (assign, nonatomic) int32_t quantity;
@property (assign, nonatomic) int32_t boosts;
@property (assign, nonatomic) int32_t date;
@end

#endif
