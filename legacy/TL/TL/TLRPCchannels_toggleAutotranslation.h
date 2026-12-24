#ifndef OG_TL_TLRPCCHANNELS_TOGGLEAUTOTRANSLATION_DECLARED
#define OG_TL_TLRPCCHANNELS_TOGGLEAUTOTRANSLATION_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_toggleAutotranslation : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) bool enabled;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_toggleAutotranslation$channels_toggleAutotranslation : TLRPCchannels_toggleAutotranslation
@end

#endif
