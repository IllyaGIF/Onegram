#ifndef OG_TL_TLRPCPHONE_SENDSIGNALINGDATA_DECLARED
#define OG_TL_TLRPCPHONE_SENDSIGNALINGDATA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPhoneCall;

@interface TLRPCphone_sendSignalingData : TLMetaRpc

@property (retain, nonatomic) TLInputPhoneCall *peer;
@property (retain, nonatomic) NSData *data;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCphone_sendSignalingData$phone_sendSignalingData : TLRPCphone_sendSignalingData


@end

#endif
