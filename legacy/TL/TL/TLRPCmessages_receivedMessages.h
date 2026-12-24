#ifndef OG_TL_TLRPCMESSAGES_RECEIVEDMESSAGES_DECLARED
#define OG_TL_TLRPCMESSAGES_RECEIVEDMESSAGES_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCmessages_receivedMessages : TLMetaRpc
@property (assign, nonatomic) int32_t max_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_receivedMessages$messages_receivedMessages : TLRPCmessages_receivedMessages
@end

#endif
