#ifndef OG_TL_TLRPCMESSAGES_DELETETOPICHISTORY_DECLARED
#define OG_TL_TLRPCMESSAGES_DELETETOPICHISTORY_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLmessages_AffectedHistory;

@interface TLRPCmessages_deleteTopicHistory : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t top_msg_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_deleteTopicHistory$messages_deleteTopicHistory : TLRPCmessages_deleteTopicHistory
@end

#endif
