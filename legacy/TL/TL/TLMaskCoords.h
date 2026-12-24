#ifndef OG_TL_TLMASKCOORDS_DECLARED
#define OG_TL_TLMASKCOORDS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLMaskCoords : NSObject <TLObject>

@property (assign, nonatomic) int32_t n;
@property (assign, nonatomic) double x;
@property (assign, nonatomic) double y;
@property (assign, nonatomic) double zoom;

@end

@interface TLMaskCoords$maskCoords : TLMaskCoords
@end

#endif
