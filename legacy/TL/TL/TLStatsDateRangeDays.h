#ifndef OG_TL_TLSTATSDATERANGEDAYS_DECLARED
#define OG_TL_TLSTATSDATERANGEDAYS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLStatsDateRangeDays : NSObject <TLObject>
@property (assign, nonatomic) int32_t min_date;
@property (assign, nonatomic) int32_t max_date;
@end

@interface TLStatsDateRangeDays$statsDateRangeDays : TLStatsDateRangeDays
@end

#endif
