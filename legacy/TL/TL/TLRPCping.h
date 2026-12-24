#ifndef OG_TL_TLRPCPING_DECLARED
#define OG_TL_TLRPCPING_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPong;

@interface TLRPCping : TLMetaRpc
@property (assign, nonatomic) int64_t ping_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCping$ping : TLRPCping
@end

#endif
