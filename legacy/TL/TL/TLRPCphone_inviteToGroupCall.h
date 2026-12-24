#ifndef OG_TL_TLRPCPHONE_INVITETOGROUPCALL_DECLARED
#define OG_TL_TLRPCPHONE_INVITETOGROUPCALL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGroupCall;
@class TLUpdates;

@interface TLRPCphone_inviteToGroupCall : TLMetaRpc
@property (retain, nonatomic) TLInputGroupCall *call;
@property (retain, nonatomic) NSArray *users;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_inviteToGroupCall$phone_inviteToGroupCall : TLRPCphone_inviteToGroupCall
@end

#endif
