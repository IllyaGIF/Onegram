#ifndef OG_TL_TLRPCCHANNELS_EDITTITLE_DECLARED
#define OG_TL_TLRPCCHANNELS_EDITTITLE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLUpdates;

@interface TLRPCchannels_editTitle : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) NSString *title;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_editTitle$channels_editTitle : TLRPCchannels_editTitle
@end

#endif
