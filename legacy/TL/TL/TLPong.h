#ifndef OG_TL_TLPONG_DECLARED
#define OG_TL_TLPONG_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLPong : NSObject <TLObject>

@property (assign, nonatomic) int64_t msg_id;
@property (assign, nonatomic) int64_t ping_id;

@end

@interface TLPong$pong : TLPong


@end

#endif
