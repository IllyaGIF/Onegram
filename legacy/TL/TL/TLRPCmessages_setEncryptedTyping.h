#ifndef OG_TL_TLRPCMESSAGES_SETENCRYPTEDTYPING_DECLARED
#define OG_TL_TLRPCMESSAGES_SETENCRYPTEDTYPING_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputEncryptedChat;

@interface TLRPCmessages_setEncryptedTyping : TLMetaRpc
@property (retain, nonatomic) TLInputEncryptedChat *peer;
@property (assign, nonatomic) bool typing;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_setEncryptedTyping$messages_setEncryptedTyping : TLRPCmessages_setEncryptedTyping
@end

#endif
