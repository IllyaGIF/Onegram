#ifndef OG_TL_TLRPCPHONE_ACCEPTCALL_DECLARED
#define OG_TL_TLRPCPHONE_ACCEPTCALL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPhoneCall;
@class TLPhoneCallProtocol;
@class TLphone_PhoneCall;

@interface TLRPCphone_acceptCall : TLMetaRpc
@property (retain, nonatomic) TLInputPhoneCall *peer;
@property (retain, nonatomic) NSData *g_b;
@property (retain, nonatomic) TLPhoneCallProtocol *protocol;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_acceptCall$phone_acceptCall : TLRPCphone_acceptCall
@end

#endif
