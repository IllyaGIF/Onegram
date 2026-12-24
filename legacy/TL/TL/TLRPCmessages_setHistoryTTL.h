#ifndef OG_TL_TLRPCMESSAGES_SETHISTORYTTL_DECLARED
#define OG_TL_TLRPCMESSAGES_SETHISTORYTTL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLUpdates;

@interface TLRPCmessages_setHistoryTTL : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t period;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_setHistoryTTL$messages_setHistoryTTL : TLRPCmessages_setHistoryTTL
@end

#endif
