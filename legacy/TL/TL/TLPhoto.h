#ifndef OG_TL_TLPHOTO_DECLARED
#define OG_TL_TLPHOTO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLGeoPoint;

@interface TLPhoto : NSObject <TLObject>

@property (assign, nonatomic) int64_t n_id;

@end

@interface TLPhoto$photoEmpty : TLPhoto
@end

@interface TLPhoto$wallPhoto : TLPhoto

@property (assign, nonatomic) int64_t access_hash;
@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int32_t date;
@property (retain, nonatomic) NSString *caption;
@property (retain, nonatomic) TLGeoPoint *geo;
@property (assign, nonatomic) bool unread;
@property (retain, nonatomic) NSArray *sizes;

@end

@interface TLPhoto$photo : TLPhoto

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t access_hash;
@property (retain, nonatomic) NSData *file_reference;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int32_t dc_id;
@property (retain, nonatomic) NSArray *sizes;

@end

#endif
