#ifndef OG_TL_TLRPCCONTACTS_GETREQUESTS_DECLARED
#define OG_TL_TLRPCCONTACTS_GETREQUESTS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLcontacts_Requests;

@interface TLRPCcontacts_getRequests : TLMetaRpc

@property (assign, nonatomic) int32_t offset;
@property (assign, nonatomic) int32_t limit;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCcontacts_getRequests$contacts_getRequests : TLRPCcontacts_getRequests


@end

#endif
