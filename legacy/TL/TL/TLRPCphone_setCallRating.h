#ifndef OG_TL_TLRPCPHONE_SETCALLRATING_DECLARED
#define OG_TL_TLRPCPHONE_SETCALLRATING_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPhoneCall;
@class TLUpdates;

@interface TLRPCphone_setCallRating : TLMetaRpc

@property (retain, nonatomic) TLInputPhoneCall *peer;
@property (assign, nonatomic) int32_t rating;
@property (retain, nonatomic) NSString *comment;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCphone_setCallRating$phone_setCallRating : TLRPCphone_setCallRating


@end

#endif
