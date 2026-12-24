#ifndef OG_TL_TLRPCMESSAGES_DELETEHISTORY_DECLARED
#define OG_TL_TLRPCMESSAGES_DELETEHISTORY_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLmessages_AffectedHistory;

@interface TLRPCmessages_deleteHistory : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t max_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_deleteHistory$messages_deleteHistory : TLRPCmessages_deleteHistory


@end

#endif
