#ifndef OG_TL_TLRPCPHONE_SAVEDEFAULTGROUPCALLJOINAS_DECLARED
#define OG_TL_TLRPCPHONE_SAVEDEFAULTGROUPCALLJOINAS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;

@interface TLRPCphone_saveDefaultGroupCallJoinAs : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) TLInputPeer *join_as;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_saveDefaultGroupCallJoinAs$phone_saveDefaultGroupCallJoinAs : TLRPCphone_saveDefaultGroupCallJoinAs
@end

#endif
