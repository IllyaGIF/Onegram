#ifndef OG_TL_TLRPCMESSAGES_READENCRYPTEDHISTORY_DECLARED
#define OG_TL_TLRPCMESSAGES_READENCRYPTEDHISTORY_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputEncryptedChat;

@interface TLRPCmessages_readEncryptedHistory : TLMetaRpc
@property (retain, nonatomic) TLInputEncryptedChat *peer;
@property (assign, nonatomic) int32_t max_date;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_readEncryptedHistory$messages_readEncryptedHistory : TLRPCmessages_readEncryptedHistory
@end

#endif
