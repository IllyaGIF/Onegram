#ifndef OG_TL_TLRPCCHANNELS_TOGGLEFORUM_DECLARED
#define OG_TL_TLRPCCHANNELS_TOGGLEFORUM_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_toggleForum : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) bool enabled;
@property (assign, nonatomic) bool tabs;
@property (assign, nonatomic) bool sidebar;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_toggleForum$channels_toggleForum : TLRPCchannels_toggleForum
@end

#endif
