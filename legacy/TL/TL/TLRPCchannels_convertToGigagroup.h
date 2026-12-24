#ifndef OG_TL_TLRPCCHANNELS_CONVERTTOGIGAGROUP_DECLARED
#define OG_TL_TLRPCCHANNELS_CONVERTTOGIGAGROUP_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_convertToGigagroup : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_convertToGigagroup$channels_convertToGigagroup : TLRPCchannels_convertToGigagroup
@end

#endif
