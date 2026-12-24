#ifndef OG_TL_TLRPCMESSAGES_SENDENCRYPTEDFILE_DECLARED
#define OG_TL_TLRPCMESSAGES_SENDENCRYPTEDFILE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputEncryptedChat;
@class TLInputEncryptedFile;
@class TLmessages_SentEncryptedMessage;

@interface TLRPCmessages_sendEncryptedFile : TLMetaRpc

@property (retain, nonatomic) TLInputEncryptedChat *peer;
@property (assign, nonatomic) int64_t random_id;
@property (retain, nonatomic) NSData *data;
@property (retain, nonatomic) TLInputEncryptedFile *file;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_sendEncryptedFile$messages_sendEncryptedFile : TLRPCmessages_sendEncryptedFile


@end

#endif
