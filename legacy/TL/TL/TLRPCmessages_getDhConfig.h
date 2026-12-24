#ifndef OG_TL_TLRPCMESSAGES_GETDHCONFIG_DECLARED
#define OG_TL_TLRPCMESSAGES_GETDHCONFIG_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLmessages_DhConfig;

@interface TLRPCmessages_getDhConfig : TLMetaRpc
@property (assign, nonatomic) int32_t version;
@property (assign, nonatomic) int32_t random_length;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_getDhConfig$messages_getDhConfig : TLRPCmessages_getDhConfig
@end

#endif
