#ifndef OG_TL_TLRPCCHANNELS_TOGGLEPREHISTORYHIDDEN_DECLARED
#define OG_TL_TLRPCCHANNELS_TOGGLEPREHISTORYHIDDEN_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_togglePreHistoryHidden : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) bool enabled;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_togglePreHistoryHidden$channels_togglePreHistoryHidden : TLRPCchannels_togglePreHistoryHidden
@end

#endif
