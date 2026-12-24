#ifndef OG_TL_TLSTATSPERCENTVALUE_DECLARED
#define OG_TL_TLSTATSPERCENTVALUE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLStatsPercentValue : NSObject <TLObject>
@property (assign, nonatomic) double part;
@property (assign, nonatomic) double total;
@end

@interface TLStatsPercentValue$statsPercentValue : TLStatsPercentValue
@end

#endif
