#ifndef OG_TL_TLRPCPHONE_DISCARDCALL_DECLARED
#define OG_TL_TLRPCPHONE_DISCARDCALL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPhoneCall;
@class TLPhoneCallDiscardReason;
@class TLUpdates;

@interface TLRPCphone_discardCall : TLMetaRpc

@property (retain, nonatomic) TLInputPhoneCall *peer;
@property (assign, nonatomic) int32_t duration;
@property (retain, nonatomic) TLPhoneCallDiscardReason *reason;
@property (assign, nonatomic) int64_t connection_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCphone_discardCall$phone_discardCall : TLRPCphone_discardCall


@end

#endif
