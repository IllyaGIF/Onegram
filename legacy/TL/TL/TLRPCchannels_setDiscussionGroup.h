#ifndef OG_TL_TLRPCCHANNELS_SETDISCUSSIONGROUP_DECLARED
#define OG_TL_TLRPCCHANNELS_SETDISCUSSIONGROUP_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;

@interface TLRPCchannels_setDiscussionGroup : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *broadcast;
@property (retain, nonatomic) TLInputChannel *group;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_setDiscussionGroup$channels_setDiscussionGroup : TLRPCchannels_setDiscussionGroup
@end

#endif
