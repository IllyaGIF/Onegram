#ifndef OG_TL_TLPREMIUM_BOOSTSLIST_DECLARED
#define OG_TL_TLPREMIUM_BOOSTSLIST_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLpremium_BoostsList : NSObject <TLObject>
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t count;
@property (retain, nonatomic) NSArray *boosts;
@property (retain, nonatomic) NSString *next_offset;
@property (retain, nonatomic) NSArray *users;
@end

@interface TLpremium_BoostsList$premium_boostsList : TLpremium_BoostsList
@end

#endif
