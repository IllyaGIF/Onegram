#ifndef OG_TL_TLINPUTENCRYPTEDCHAT_DECLARED
#define OG_TL_TLINPUTENCRYPTEDCHAT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputEncryptedChat : NSObject <TLObject>

@property (assign, nonatomic) int32_t chat_id;
@property (assign, nonatomic) int64_t access_hash;

@end

@interface TLInputEncryptedChat$inputEncryptedChat : TLInputEncryptedChat
@end

#endif
