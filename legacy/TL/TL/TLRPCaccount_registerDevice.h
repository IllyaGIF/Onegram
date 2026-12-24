#ifndef OG_TL_TLRPCACCOUNT_REGISTERDEVICE_DECLARED
#define OG_TL_TLRPCACCOUNT_REGISTERDEVICE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCaccount_registerDevice : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t token_type;
@property (retain, nonatomic) NSString *token;
@property (assign, nonatomic) bool app_sandbox;
@property (retain, nonatomic) NSData *secret;
@property (retain, nonatomic) NSArray *other_uids;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCaccount_registerDevice$account_registerDevice : TLRPCaccount_registerDevice


@end

#endif
