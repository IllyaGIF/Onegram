#ifndef OG_TL_TLRPCMESSAGES_READHISTORY_DECLARED
#define OG_TL_TLRPCMESSAGES_READHISTORY_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLmessages_AffectedMessages;

@interface TLRPCmessages_readHistory : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t max_id;
@property (assign, nonatomic) int32_t offset;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_readHistory$messages_readHistory : TLRPCmessages_readHistory


@end

#endif
