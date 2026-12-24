#ifndef OG_TL_TLRPCMESSAGES_SENDENCRYPTED_DECLARED
#define OG_TL_TLRPCMESSAGES_SENDENCRYPTED_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputEncryptedChat;
@class TLmessages_SentEncryptedMessage;

@interface TLRPCmessages_sendEncrypted : TLMetaRpc

@property (retain, nonatomic) TLInputEncryptedChat *peer;
@property (assign, nonatomic) int64_t random_id;
@property (retain, nonatomic) NSData *data;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_sendEncrypted$messages_sendEncrypted : TLRPCmessages_sendEncrypted


@end

#endif
