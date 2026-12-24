#ifndef OG_TL_TLRPCMESSAGES_GETRECENTLOCATIONS_DECLARED
#define OG_TL_TLRPCMESSAGES_GETRECENTLOCATIONS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLmessages_Messages;

@interface TLRPCmessages_getRecentLocations : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t limit;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_getRecentLocations$messages_getRecentLocations : TLRPCmessages_getRecentLocations


@end

#endif
