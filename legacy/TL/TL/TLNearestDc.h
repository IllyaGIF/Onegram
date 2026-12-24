#ifndef OG_TL_TLNEARESTDC_DECLARED
#define OG_TL_TLNEARESTDC_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLNearestDc : NSObject <TLObject>

@property (retain, nonatomic) NSString *country;
@property (assign, nonatomic) int32_t this_dc;
@property (assign, nonatomic) int32_t nearest_dc;

@end

@interface TLNearestDc$nearestDc : TLNearestDc
@end

#endif
