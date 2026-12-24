#ifndef OG_TL_TLRPCMESSAGES_SENDENCRYPTEDSERVICE_DECLARED
#define OG_TL_TLRPCMESSAGES_SENDENCRYPTEDSERVICE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputEncryptedChat;
@class TLmessages_SentEncryptedMessage;

@interface TLRPCmessages_sendEncryptedService : TLMetaRpc
@property (retain, nonatomic) TLInputEncryptedChat *peer;
@property (assign, nonatomic) int64_t random_id;
@property (retain, nonatomic) NSData *data;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_sendEncryptedService$messages_sendEncryptedService : TLRPCmessages_sendEncryptedService
@end

#endif
