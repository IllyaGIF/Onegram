#ifndef OG_TL_TLMESSAGES_SENTENCRYPTEDMESSAGE_DECLARED
#define OG_TL_TLMESSAGES_SENTENCRYPTEDMESSAGE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLEncryptedFile;

@interface TLmessages_SentEncryptedMessage : NSObject <TLObject>

@property (assign, nonatomic) int32_t date;

@end

@interface TLmessages_SentEncryptedMessage$messages_sentEncryptedMessage : TLmessages_SentEncryptedMessage
@end

@interface TLmessages_SentEncryptedMessage$messages_sentEncryptedFile : TLmessages_SentEncryptedMessage
@property (retain, nonatomic) TLEncryptedFile *file;
@end

#endif
