#ifndef OG_TL_TLRPCMESSAGES_FORWARDMESSAGESMETA_DECLARED
#define OG_TL_TLRPCMESSAGES_FORWARDMESSAGESMETA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLUpdates;

@interface TLRPCmessages_forwardMessages : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *from_peer;
@property (retain, nonatomic) NSArray *n_id;
@property (retain, nonatomic) NSArray *random_id;
@property (retain, nonatomic) TLInputPeer *to_peer;
@property (assign, nonatomic) int64_t grouped_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

#endif
