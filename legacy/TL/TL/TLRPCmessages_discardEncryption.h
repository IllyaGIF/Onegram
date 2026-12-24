#ifndef OG_TL_TLRPCMESSAGES_DISCARDENCRYPTION_DECLARED
#define OG_TL_TLRPCMESSAGES_DISCARDENCRYPTION_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCmessages_discardEncryption : TLMetaRpc

@property (assign, nonatomic) int32_t chat_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_discardEncryption$messages_discardEncryption : TLRPCmessages_discardEncryption


@end

#endif
