#ifndef OG_TL_TLRPCMESSAGES_HIDEALLCHATJOINREQUESTS_DECLARED
#define OG_TL_TLRPCMESSAGES_HIDEALLCHATJOINREQUESTS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLUpdates;

@interface TLRPCmessages_hideAllChatJoinRequests : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) NSString *link;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_hideAllChatJoinRequests$messages_hideAllChatJoinRequests : TLRPCmessages_hideAllChatJoinRequests
@end

#endif
