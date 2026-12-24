#ifndef OG_TL_TLRPCPHONE_LEAVEGROUPCALL_DECLARED
#define OG_TL_TLRPCPHONE_LEAVEGROUPCALL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGroupCall;
@class TLUpdates;

@interface TLRPCphone_leaveGroupCall : TLMetaRpc
@property (retain, nonatomic) TLInputGroupCall *call;
@property (assign, nonatomic) int32_t source;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_leaveGroupCall$phone_leaveGroupCall : TLRPCphone_leaveGroupCall
@end

#endif
