#ifndef OG_TL_TLINPUTPHOTOCROP_DECLARED
#define OG_TL_TLINPUTPHOTOCROP_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputPhotoCrop : NSObject <TLObject>


@end

@interface TLInputPhotoCrop$inputPhotoCropAuto : TLInputPhotoCrop


@end

@interface TLInputPhotoCrop$inputPhotoCrop : TLInputPhotoCrop

@property (assign, nonatomic) double crop_left;
@property (assign, nonatomic) double crop_top;
@property (assign, nonatomic) double crop_width;

@end

#endif
