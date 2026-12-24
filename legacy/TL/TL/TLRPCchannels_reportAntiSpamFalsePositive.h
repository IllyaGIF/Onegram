#ifndef OG_TL_TLRPCCHANNELS_REPORTANTISPAMFALSEPOSITIVE_DECLARED
#define OG_TL_TLRPCCHANNELS_REPORTANTISPAMFALSEPOSITIVE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;

@interface TLRPCchannels_reportAntiSpamFalsePositive : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) int32_t msg_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_reportAntiSpamFalsePositive$channels_reportAntiSpamFalsePositive : TLRPCchannels_reportAntiSpamFalsePositive
@end

#endif
