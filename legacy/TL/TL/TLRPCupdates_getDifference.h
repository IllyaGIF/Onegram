#ifndef OG_TL_TLRPCUPDATES_GETDIFFERENCE_DECLARED
#define OG_TL_TLRPCUPDATES_GETDIFFERENCE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLupdates_Difference;

@interface TLRPCupdates_getDifference : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t pts;
@property (assign, nonatomic) int32_t pts_limit;
@property (assign, nonatomic) int32_t pts_total_limit;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int32_t qts;
@property (assign, nonatomic) int32_t qts_limit;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCupdates_getDifference$updates_getDifference : TLRPCupdates_getDifference

- (void)TLserialize:(NSOutputStream *)os;

@end

#endif
