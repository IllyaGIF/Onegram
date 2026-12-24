#ifndef OG_TL_TLINPUTPHOTO_DECLARED
#define OG_TL_TLINPUTPHOTO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputPhoto : NSObject <TLObject>


@end

@interface TLInputPhoto$inputPhotoEmpty : TLInputPhoto
@end

@interface TLInputPhoto$inputPhoto : TLInputPhoto
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@property (retain, nonatomic) NSData *file_reference;
@end

#endif
