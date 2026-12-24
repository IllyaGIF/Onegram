#ifndef OG_TL_TLRPCMESSAGES_DELETEMESSAGES_DECLARED
#define OG_TL_TLRPCMESSAGES_DELETEMESSAGES_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLmessages_AffectedMessages;

@interface TLRPCmessages_deleteMessages : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSArray *n_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_deleteMessages$messages_deleteMessages : TLRPCmessages_deleteMessages
@end

#endif
