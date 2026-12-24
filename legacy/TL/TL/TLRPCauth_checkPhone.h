#ifndef OG_TL_TLRPCAUTH_CHECKPHONE_DECLARED
#define OG_TL_TLRPCAUTH_CHECKPHONE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLauth_CheckedPhone;

@interface TLRPCauth_checkPhone : TLMetaRpc

@property (retain, nonatomic) NSString *phone_number;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCauth_checkPhone$auth_checkPhone : TLRPCauth_checkPhone


@end

#endif
