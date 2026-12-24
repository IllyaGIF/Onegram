#ifndef OG_TL_TLRPCMESSAGES_RECEIVEDQUEUE_DECLARED
#define OG_TL_TLRPCMESSAGES_RECEIVEDQUEUE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCmessages_receivedQueue : TLMetaRpc
@property (assign, nonatomic) int32_t max_qts;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_receivedQueue$messages_receivedQueue : TLRPCmessages_receivedQueue
@end

#endif
