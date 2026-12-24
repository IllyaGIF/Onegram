#ifndef OG_TL_TLRPCMESSAGES_EDITCHATDEFAULTBANNEDRIGHTS_DECLARED
#define OG_TL_TLRPCMESSAGES_EDITCHATDEFAULTBANNEDRIGHTS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLChatBannedRights;
@class TLInputPeer;
@class TLUpdates;

@interface TLRPCmessages_editChatDefaultBannedRights : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) TLChatBannedRights *banned_rights;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_editChatDefaultBannedRights$messages_editChatDefaultBannedRights : TLRPCmessages_editChatDefaultBannedRights
@end

#endif
