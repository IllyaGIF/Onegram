#ifndef OG_TL_TLUSERPROFILEPHOTO_DECLARED
#define OG_TL_TLUSERPROFILEPHOTO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLFileLocation;

@interface TLUserProfilePhoto : NSObject <TLObject>


@end

@interface TLUserProfilePhoto$userProfilePhotoEmpty : TLUserProfilePhoto
@end

@interface TLUserProfilePhoto$userProfilePhoto : TLUserProfilePhoto

@property (assign, nonatomic) int64_t photo_id;
@property (assign, nonatomic) int32_t dc_id;
@property (retain, nonatomic) TLFileLocation *photo_small;
@property (retain, nonatomic) TLFileLocation *photo_big;

@end

#endif
