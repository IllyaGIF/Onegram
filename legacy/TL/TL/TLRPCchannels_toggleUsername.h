#ifndef OG_TL_TLRPCCHANNELS_TOGGLEUSERNAME_DECLARED
#define OG_TL_TLRPCCHANNELS_TOGGLEUSERNAME_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;

@interface TLRPCchannels_toggleUsername : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) NSString *username;
@property (assign, nonatomic) bool active;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_toggleUsername$channels_toggleUsername : TLRPCchannels_toggleUsername
@end

#endif
