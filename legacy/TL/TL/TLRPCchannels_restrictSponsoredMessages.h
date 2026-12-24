#ifndef OG_TL_TLRPCCHANNELS_RESTRICTSPONSOREDMESSAGES_DECLARED
#define OG_TL_TLRPCCHANNELS_RESTRICTSPONSOREDMESSAGES_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_restrictSponsoredMessages : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) bool restricted;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_restrictSponsoredMessages$channels_restrictSponsoredMessages : TLRPCchannels_restrictSponsoredMessages
@end

#endif
