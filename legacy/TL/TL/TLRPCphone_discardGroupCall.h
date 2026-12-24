#ifndef OG_TL_TLRPCPHONE_DISCARDGROUPCALL_DECLARED
#define OG_TL_TLRPCPHONE_DISCARDGROUPCALL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGroupCall;
@class TLUpdates;

@interface TLRPCphone_discardGroupCall : TLMetaRpc
@property (retain, nonatomic) TLInputGroupCall *call;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_discardGroupCall$phone_discardGroupCall : TLRPCphone_discardGroupCall
@end

#endif
