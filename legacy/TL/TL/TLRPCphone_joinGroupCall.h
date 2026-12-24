#ifndef OG_TL_TLRPCPHONE_JOINGROUPCALL_DECLARED
#define OG_TL_TLRPCPHONE_JOINGROUPCALL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLDataJSON;
@class TLInputGroupCall;
@class TLInputPeer;
@class TLUpdates;
@class TLint256;

@interface TLRPCphone_joinGroupCall : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputGroupCall *call;
@property (retain, nonatomic) TLInputPeer *join_as;
@property (retain, nonatomic) NSString *invite_hash;
@property (retain, nonatomic) TLint256 *public_key;
@property (retain, nonatomic) NSData *block;
@property (retain, nonatomic) TLDataJSON *params;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_joinGroupCall$phone_joinGroupCall : TLRPCphone_joinGroupCall
@end

#endif
