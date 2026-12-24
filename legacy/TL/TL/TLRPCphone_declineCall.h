#ifndef OG_TL_TLRPCPHONE_DECLINECALL_DECLARED
#define OG_TL_TLRPCPHONE_DECLINECALL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPhoneCall;

@interface TLRPCphone_declineCall : TLMetaRpc

@property (retain, nonatomic) TLInputPhoneCall *n_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCphone_declineCall$phone_declineCall : TLRPCphone_declineCall


@end

#endif
