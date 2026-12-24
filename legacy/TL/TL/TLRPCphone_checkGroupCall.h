#ifndef OG_TL_TLRPCPHONE_CHECKGROUPCALL_DECLARED
#define OG_TL_TLRPCPHONE_CHECKGROUPCALL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGroupCall;

@interface TLRPCphone_checkGroupCall : TLMetaRpc
@property (retain, nonatomic) TLInputGroupCall *call;
@property (retain, nonatomic) NSArray *sources;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_checkGroupCall$phone_checkGroupCall : TLRPCphone_checkGroupCall
@end

#endif
