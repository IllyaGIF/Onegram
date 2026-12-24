#ifndef OG_TL_TLINPUTPHONECALL_DECLARED
#define OG_TL_TLINPUTPHONECALL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputPhoneCall : NSObject <TLObject>

@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;

@end

@interface TLInputPhoneCall$inputPhoneCall : TLInputPhoneCall
@end

#endif
