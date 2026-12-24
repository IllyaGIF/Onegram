#ifndef OG_TL_TLINPUTSTICKEREDMEDIA_DECLARED
#define OG_TL_TLINPUTSTICKEREDMEDIA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPhoto;
@class TLInputDocument;

@interface TLInputStickeredMedia : NSObject <TLObject>


@end

@interface TLInputStickeredMedia$inputStickeredMediaPhoto : TLInputStickeredMedia
@property (retain, nonatomic) TLInputPhoto *n_id;
@end

@interface TLInputStickeredMedia$inputStickeredMediaDocument : TLInputStickeredMedia
@property (retain, nonatomic) TLInputDocument *n_id;
@end

#endif
