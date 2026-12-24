#ifndef OG_TL_TLRPCPHONE_RECEIVEDCALL_DECLARED
#define OG_TL_TLRPCPHONE_RECEIVEDCALL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPhoneCall;

@interface TLRPCphone_receivedCall : TLMetaRpc
@property (retain, nonatomic) TLInputPhoneCall *peer;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_receivedCall$phone_receivedCall : TLRPCphone_receivedCall
@end

#endif
