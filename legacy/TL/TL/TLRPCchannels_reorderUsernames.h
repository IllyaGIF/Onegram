#ifndef OG_TL_TLRPCCHANNELS_REORDERUSERNAMES_DECLARED
#define OG_TL_TLRPCCHANNELS_REORDERUSERNAMES_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;

@interface TLRPCchannels_reorderUsernames : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) NSArray *order;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_reorderUsernames$channels_reorderUsernames : TLRPCchannels_reorderUsernames
@end

#endif
