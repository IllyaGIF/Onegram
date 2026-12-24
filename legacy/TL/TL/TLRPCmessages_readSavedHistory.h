#ifndef OG_TL_TLRPCMESSAGES_READSAVEDHISTORY_DECLARED
#define OG_TL_TLRPCMESSAGES_READSAVEDHISTORY_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;

@interface TLRPCmessages_readSavedHistory : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *parent_peer;
@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t max_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_readSavedHistory$messages_readSavedHistory : TLRPCmessages_readSavedHistory
@end

#endif
