#ifndef OG_TL_TLENCRYPTEDMESSAGE_DECLARED
#define OG_TL_TLENCRYPTEDMESSAGE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLEncryptedFile;

@interface TLEncryptedMessage : NSObject <TLObject>

@property (assign, nonatomic) int64_t random_id;
@property (assign, nonatomic) int32_t chat_id;
@property (assign, nonatomic) int32_t date;
@property (retain, nonatomic) NSData *bytes;

@end

@interface TLEncryptedMessage$encryptedMessage : TLEncryptedMessage
@property (retain, nonatomic) TLEncryptedFile *file;
@end

@interface TLEncryptedMessage$encryptedMessageService : TLEncryptedMessage
@end

#endif
