#ifndef OG_TL_TLRPCPHONE_REQUESTCALL_DECLARED
#define OG_TL_TLRPCPHONE_REQUESTCALL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;
@class TLPhoneCallProtocol;
@class TLphone_PhoneCall;

@interface TLRPCphone_requestCall : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputUser *user_id;
@property (assign, nonatomic) int32_t random_id;
@property (retain, nonatomic) NSData *g_a_hash;
@property (retain, nonatomic) TLPhoneCallProtocol *protocol;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCphone_requestCall$phone_requestCall : TLRPCphone_requestCall


@end

#endif
