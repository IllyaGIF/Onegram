#ifndef OG_TL_TLRPCPHONE_STARTSCHEDULEDGROUPCALL_DECLARED
#define OG_TL_TLRPCPHONE_STARTSCHEDULEDGROUPCALL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGroupCall;
@class TLUpdates;

@interface TLRPCphone_startScheduledGroupCall : TLMetaRpc
@property (retain, nonatomic) TLInputGroupCall *call;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_startScheduledGroupCall$phone_startScheduledGroupCall : TLRPCphone_startScheduledGroupCall
@end

#endif
