#ifndef OG_TL_TLRPCACCOUNT_SETPRIVACY_DECLARED
#define OG_TL_TLRPCACCOUNT_SETPRIVACY_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPrivacyKey;
@class TLaccount_PrivacyRules;

@interface TLRPCaccount_setPrivacy : TLMetaRpc
@property (retain, nonatomic) TLInputPrivacyKey *key;
@property (retain, nonatomic) NSArray *rules;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_setPrivacy$account_setPrivacy : TLRPCaccount_setPrivacy
@end

#endif
