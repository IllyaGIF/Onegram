#ifndef OG_TL_TLRPCMESSAGES_GETPEERDIALOGS_DECLARED
#define OG_TL_TLRPCMESSAGES_GETPEERDIALOGS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLmessages_PeerDialogs;

@interface TLRPCmessages_getPeerDialogs : TLMetaRpc
@property (retain, nonatomic) NSArray *peers;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_getPeerDialogs$messages_getPeerDialogs : TLRPCmessages_getPeerDialogs
@end

#endif
