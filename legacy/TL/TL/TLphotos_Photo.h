#ifndef OG_TL_TLPHOTOS_PHOTO_DECLARED
#define OG_TL_TLPHOTOS_PHOTO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPhoto;

@interface TLphotos_Photo : NSObject <TLObject>

@property (retain, nonatomic) TLPhoto *photo;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLphotos_Photo$photos_photo : TLphotos_Photo
@end

#endif
