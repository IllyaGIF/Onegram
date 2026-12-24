#ifndef OG_TL_TLRPCPHONE_CONFIRMCALL_DECLARED
#define OG_TL_TLRPCPHONE_CONFIRMCALL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPhoneCall;
@class TLPhoneCallProtocol;
@class TLphone_PhoneCall;

@interface TLRPCphone_confirmCall : TLMetaRpc

@property (retain, nonatomic) TLInputPhoneCall *peer;
@property (retain, nonatomic) NSData *g_a;
@property (assign, nonatomic) int64_t key_fingerprint;
@property (retain, nonatomic) TLPhoneCallProtocol *protocol;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCphone_confirmCall$phone_confirmCall : TLRPCphone_confirmCall


@end

#endif
