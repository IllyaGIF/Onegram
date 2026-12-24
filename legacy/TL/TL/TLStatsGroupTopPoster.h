#ifndef OG_TL_TLSTATSGROUPTOPPOSTER_DECLARED
#define OG_TL_TLSTATSGROUPTOPPOSTER_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLStatsGroupTopPoster : NSObject <TLObject>
@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int32_t messages;
@property (assign, nonatomic) int32_t avg_chars;
@end

@interface TLStatsGroupTopPoster$statsGroupTopPoster : TLStatsGroupTopPoster
@end

#endif
