#ifndef OG_TL_TLFUTURESALT_DECLARED
#define OG_TL_TLFUTURESALT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLFutureSalt : NSObject <TLObject>

@property (assign, nonatomic) int32_t valid_since;
@property (assign, nonatomic) int32_t valid_until;
@property (assign, nonatomic) int64_t salt;

@end

@interface TLFutureSalt$futureSalt : TLFutureSalt


@end

#endif
