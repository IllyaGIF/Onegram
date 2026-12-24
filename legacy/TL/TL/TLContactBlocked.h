#ifndef OG_TL_TLCONTACTBLOCKED_DECLARED
#define OG_TL_TLCONTACTBLOCKED_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLContactBlocked : NSObject <TLObject>

@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int32_t date;

@end

@interface TLContactBlocked$contactBlocked : TLContactBlocked


@end

#endif
