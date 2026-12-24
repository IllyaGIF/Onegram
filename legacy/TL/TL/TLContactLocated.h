#ifndef OG_TL_TLCONTACTLOCATED_DECLARED
#define OG_TL_TLCONTACTLOCATED_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLGeoPoint;

@interface TLContactLocated : NSObject <TLObject>

@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int32_t distance;

@end

@interface TLContactLocated$contactLocated : TLContactLocated

@property (assign, nonatomic) int64_t user_id;
@property (retain, nonatomic) TLGeoPoint *location;

@end

@interface TLContactLocated$contactLocatedPreview : TLContactLocated

@property (retain, nonatomic) NSString *n_hash;
@property (assign, nonatomic) bool hidden;

@end

#endif
