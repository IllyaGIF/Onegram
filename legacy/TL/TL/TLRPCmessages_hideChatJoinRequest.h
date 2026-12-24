#ifndef OG_TL_TLRPCMESSAGES_HIDECHATJOINREQUEST_DECLARED
#define OG_TL_TLRPCMESSAGES_HIDECHATJOINREQUEST_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLInputUser;
@class TLUpdates;

@interface TLRPCmessages_hideChatJoinRequest : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) TLInputUser *user_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_hideChatJoinRequest$messages_hideChatJoinRequest : TLRPCmessages_hideChatJoinRequest
@end

#endif
