#ifndef OG_TL_TLPREMIUM_BOOSTSSTATUS_DECLARED
#define OG_TL_TLPREMIUM_BOOSTSSTATUS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLStatsPercentValue;

@interface TLpremium_BoostsStatus : NSObject <TLObject>
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t level;
@property (assign, nonatomic) int32_t current_level_boosts;
@property (assign, nonatomic) int32_t boosts;
@property (assign, nonatomic) int32_t gift_boosts;
@property (assign, nonatomic) int32_t next_level_boosts;
@property (retain, nonatomic) TLStatsPercentValue *premium_audience;
@property (retain, nonatomic) NSString *boost_url;
@property (retain, nonatomic) NSArray *prepaid_giveaways;
@property (retain, nonatomic) NSArray *my_boost_slots;
@end

@interface TLpremium_BoostsStatus$premium_boostsStatus : TLpremium_BoostsStatus
@end

#endif
