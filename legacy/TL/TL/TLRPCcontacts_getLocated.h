#ifndef OG_TL_TLRPCCONTACTS_GETLOCATED_DECLARED
#define OG_TL_TLRPCCONTACTS_GETLOCATED_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGeoPoint;
@class TLcontacts_Located;

@interface TLRPCcontacts_getLocated : TLMetaRpc

@property (retain, nonatomic) TLInputGeoPoint *geo_point;
@property (assign, nonatomic) bool hidden;
@property (assign, nonatomic) int32_t radius;
@property (assign, nonatomic) int32_t limit;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCcontacts_getLocated$contacts_getLocated : TLRPCcontacts_getLocated


@end

#endif
