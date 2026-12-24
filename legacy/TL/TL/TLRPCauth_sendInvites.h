#ifndef OG_TL_TLRPCAUTH_SENDINVITES_DECLARED
#define OG_TL_TLRPCAUTH_SENDINVITES_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCauth_sendInvites : TLMetaRpc

@property (retain, nonatomic) NSArray *phone_numbers;
@property (retain, nonatomic) NSString *message;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCauth_sendInvites$auth_sendInvites : TLRPCauth_sendInvites


@end

#endif
