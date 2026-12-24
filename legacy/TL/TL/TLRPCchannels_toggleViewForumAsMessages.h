#ifndef OG_TL_TLRPCCHANNELS_TOGGLEVIEWFORUMASMESSAGES_DECLARED
#define OG_TL_TLRPCCHANNELS_TOGGLEVIEWFORUMASMESSAGES_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_toggleViewForumAsMessages : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) bool enabled;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_toggleViewForumAsMessages$channels_toggleViewForumAsMessages : TLRPCchannels_toggleViewForumAsMessages
@end

#endif
