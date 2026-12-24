#ifndef OG_TL_TLSTATSABSVALUEANDPREV_DECLARED
#define OG_TL_TLSTATSABSVALUEANDPREV_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLStatsAbsValueAndPrev : NSObject <TLObject>
@property (assign, nonatomic) double current;
@property (assign, nonatomic) double previous;
@end

@interface TLStatsAbsValueAndPrev$statsAbsValueAndPrev : TLStatsAbsValueAndPrev
@end

#endif
