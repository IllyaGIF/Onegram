#ifndef OG_TL_TLRPCACCOUNT_UPDATEUSERNAME_DECLARED
#define OG_TL_TLRPCACCOUNT_UPDATEUSERNAME_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLUser;

@interface TLRPCaccount_updateUsername : TLMetaRpc
@property (retain, nonatomic) NSString *username;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCaccount_updateUsername$account_updateUsername : TLRPCaccount_updateUsername
@end

#endif
