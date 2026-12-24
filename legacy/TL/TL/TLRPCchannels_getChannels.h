#ifndef OG_TL_TLRPCCHANNELS_GETCHANNELS_DECLARED
#define OG_TL_TLRPCCHANNELS_GETCHANNELS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLmessages_Chats;

@interface TLRPCchannels_getChannels : TLMetaRpc
@property (retain, nonatomic) NSArray *n_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_getChannels$channels_getChannels : TLRPCchannels_getChannels
@end

#endif
