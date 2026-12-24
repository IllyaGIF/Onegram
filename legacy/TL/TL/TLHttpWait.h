#ifndef OG_TL_TLHTTPWAIT_DECLARED
#define OG_TL_TLHTTPWAIT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLHttpWait : NSObject <TLObject>

@property (assign, nonatomic) int32_t max_delay;
@property (assign, nonatomic) int32_t wait_after;
@property (assign, nonatomic) int32_t max_wait;

@end

@interface TLHttpWait$http_wait : TLHttpWait


@end

#endif
