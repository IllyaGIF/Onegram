#ifndef OG_TL_TLRPCMESSAGES_EDITCHATABOUT_DECLARED
#define OG_TL_TLRPCMESSAGES_EDITCHATABOUT_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;

@interface TLRPCmessages_editChatAbout : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) NSString *about;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_editChatAbout$messages_editChatAbout : TLRPCmessages_editChatAbout
@end

#endif
