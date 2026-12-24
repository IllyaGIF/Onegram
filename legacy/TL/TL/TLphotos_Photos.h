#ifndef OG_TL_TLPHOTOS_PHOTOS_DECLARED
#define OG_TL_TLPHOTOS_PHOTOS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLphotos_Photos : NSObject <TLObject>

@property (retain, nonatomic) NSArray *photos;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLphotos_Photos$photos_photos : TLphotos_Photos
@end

@interface TLphotos_Photos$photos_photosSlice : TLphotos_Photos
@property (assign, nonatomic) int32_t count;
@end

#endif
