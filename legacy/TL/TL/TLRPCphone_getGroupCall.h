#ifndef OG_TL_TLRPCPHONE_GETGROUPCALL_DECLARED
#define OG_TL_TLRPCPHONE_GETGROUPCALL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGroupCall;
@class TLphone_GroupCall;

@interface TLRPCphone_getGroupCall : TLMetaRpc
@property (retain, nonatomic) TLInputGroupCall *call;
@property (assign, nonatomic) int32_t limit;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_getGroupCall$phone_getGroupCall : TLRPCphone_getGroupCall
@end

#endif
