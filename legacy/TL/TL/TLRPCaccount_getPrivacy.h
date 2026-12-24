#ifndef OG_TL_TLRPCACCOUNT_GETPRIVACY_DECLARED
#define OG_TL_TLRPCACCOUNT_GETPRIVACY_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPrivacyKey;
@class TLaccount_PrivacyRules;

@interface TLRPCaccount_getPrivacy : TLMetaRpc
@property (retain, nonatomic) TLInputPrivacyKey *key;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_getPrivacy$account_getPrivacy : TLRPCaccount_getPrivacy
@end

#endif
