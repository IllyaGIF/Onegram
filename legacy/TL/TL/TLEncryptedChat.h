#ifndef OG_TL_TLENCRYPTEDCHAT_DECLARED
#define OG_TL_TLENCRYPTEDCHAT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLEncryptedChat : NSObject <TLObject>

@property (assign, nonatomic) int32_t n_id;

@end

@interface TLEncryptedChat$encryptedChatEmpty : TLEncryptedChat
@end

@interface TLEncryptedChat$encryptedChatWaiting : TLEncryptedChat

@property (assign, nonatomic) int64_t access_hash;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int64_t admin_id;
@property (assign, nonatomic) int64_t participant_id;

@end

@interface TLEncryptedChat$encryptedChatDiscarded : TLEncryptedChat


@end

@interface TLEncryptedChat$encryptedChatRequested : TLEncryptedChat

@property (assign, nonatomic) int64_t access_hash;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int64_t admin_id;
@property (assign, nonatomic) int64_t participant_id;
@property (retain, nonatomic) NSData *g_a;

@end

@interface TLEncryptedChat$encryptedChat : TLEncryptedChat

@property (assign, nonatomic) int64_t access_hash;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int64_t admin_id;
@property (assign, nonatomic) int64_t participant_id;
@property (retain, nonatomic) NSData *g_a_or_b;
@property (assign, nonatomic) int64_t key_fingerprint;

@end

#endif
