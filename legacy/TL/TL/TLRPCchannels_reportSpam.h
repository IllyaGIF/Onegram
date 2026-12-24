#ifndef OG_TL_TLRPCCHANNELS_REPORTSPAM_DECLARED
#define OG_TL_TLRPCCHANNELS_REPORTSPAM_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLInputPeer;

@interface TLRPCchannels_reportSpam : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) TLInputPeer *participant;
@property (retain, nonatomic) NSArray *n_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_reportSpam$channels_reportSpam : TLRPCchannels_reportSpam
@end

#endif
