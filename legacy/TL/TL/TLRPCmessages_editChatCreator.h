#ifndef OG_TL_TLRPCMESSAGES_EDITCHATCREATOR_DECLARED
#define OG_TL_TLRPCMESSAGES_EDITCHATCREATOR_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputCheckPasswordSRP;
@class TLInputPeer;
@class TLInputUser;
@class TLUpdates;

@interface TLRPCmessages_editChatCreator : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) TLInputUser *user_id;
@property (retain, nonatomic) TLInputCheckPasswordSRP *password;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_editChatCreator$messages_editChatCreator : TLRPCmessages_editChatCreator
@end

#endif
