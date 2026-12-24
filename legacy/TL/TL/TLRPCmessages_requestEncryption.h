#ifndef OG_TL_TLRPCMESSAGES_REQUESTENCRYPTION_DECLARED
#define OG_TL_TLRPCMESSAGES_REQUESTENCRYPTION_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLEncryptedChat;
@class TLInputUser;

@interface TLRPCmessages_requestEncryption : TLMetaRpc
@property (retain, nonatomic) TLInputUser *user_id;
@property (assign, nonatomic) int32_t random_id;
@property (retain, nonatomic) NSData *g_a;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_requestEncryption$messages_requestEncryption : TLRPCmessages_requestEncryption
@end

#endif
