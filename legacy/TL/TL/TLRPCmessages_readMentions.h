#ifndef OG_TL_TLRPCMESSAGES_READMENTIONS_DECLARED
#define OG_TL_TLRPCMESSAGES_READMENTIONS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLmessages_AffectedHistory;

@interface TLRPCmessages_readMentions : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_readMentions$messages_readMentions : TLRPCmessages_readMentions


@end

#endif
