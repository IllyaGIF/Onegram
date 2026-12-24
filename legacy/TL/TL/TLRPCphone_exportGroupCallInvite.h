#ifndef OG_TL_TLRPCPHONE_EXPORTGROUPCALLINVITE_DECLARED
#define OG_TL_TLRPCPHONE_EXPORTGROUPCALLINVITE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGroupCall;
@class TLphone_ExportedGroupCallInvite;

@interface TLRPCphone_exportGroupCallInvite : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputGroupCall *call;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_exportGroupCallInvite$phone_exportGroupCallInvite : TLRPCphone_exportGroupCallInvite
@end

#endif
