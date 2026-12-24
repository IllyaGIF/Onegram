#ifndef OG_TL_TLRPCSTATS_GETMESSAGEPUBLICFORWARDS_DECLARED
#define OG_TL_TLRPCSTATS_GETMESSAGEPUBLICFORWARDS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLstats_PublicForwards;

@interface TLRPCstats_getMessagePublicForwards : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) int32_t msg_id;
@property (retain, nonatomic) NSString *offset;
@property (assign, nonatomic) int32_t limit;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCstats_getMessagePublicForwards$stats_getMessagePublicForwards : TLRPCstats_getMessagePublicForwards
@end

#endif
