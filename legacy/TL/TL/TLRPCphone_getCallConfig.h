#ifndef OG_TL_TLRPCPHONE_GETCALLCONFIG_DECLARED
#define OG_TL_TLRPCPHONE_GETCALLCONFIG_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLDataJSON;

@interface TLRPCphone_getCallConfig : TLMetaRpc
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_getCallConfig$phone_getCallConfig : TLRPCphone_getCallConfig
@end

#endif
