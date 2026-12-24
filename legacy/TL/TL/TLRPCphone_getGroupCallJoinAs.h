#ifndef OG_TL_TLRPCPHONE_GETGROUPCALLJOINAS_DECLARED
#define OG_TL_TLRPCPHONE_GETGROUPCALLJOINAS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLphone_JoinAsPeers;

@interface TLRPCphone_getGroupCallJoinAs : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_getGroupCallJoinAs$phone_getGroupCallJoinAs : TLRPCphone_getGroupCallJoinAs
@end

#endif
