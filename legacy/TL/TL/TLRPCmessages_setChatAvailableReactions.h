#ifndef OG_TL_TLRPCMESSAGES_SETCHATAVAILABLEREACTIONS_DECLARED
#define OG_TL_TLRPCMESSAGES_SETCHATAVAILABLEREACTIONS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLChatReactions;
@class TLInputPeer;
@class TLUpdates;

@interface TLRPCmessages_setChatAvailableReactions : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) TLChatReactions *available_reactions;
@property (assign, nonatomic) int32_t reactions_limit;
@property (assign, nonatomic) bool paid_enabled;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_setChatAvailableReactions$messages_setChatAvailableReactions : TLRPCmessages_setChatAvailableReactions
@end

#endif
