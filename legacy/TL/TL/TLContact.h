#ifndef OG_TL_TLCONTACT_DECLARED
#define OG_TL_TLCONTACT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLContact : NSObject <TLObject>

@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) bool mutual;

@end

@interface TLContact$contact : TLContact


@end

#endif
