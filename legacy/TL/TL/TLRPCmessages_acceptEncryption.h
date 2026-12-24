#ifndef OG_TL_TLRPCMESSAGES_ACCEPTENCRYPTION_DECLARED
#define OG_TL_TLRPCMESSAGES_ACCEPTENCRYPTION_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLEncryptedChat;
@class TLInputEncryptedChat;

@interface TLRPCmessages_acceptEncryption : TLMetaRpc
@property (retain, nonatomic) TLInputEncryptedChat *peer;
@property (retain, nonatomic) NSData *g_b;
@property (assign, nonatomic) int64_t key_fingerprint;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_acceptEncryption$messages_acceptEncryption : TLRPCmessages_acceptEncryption
@end

#endif
