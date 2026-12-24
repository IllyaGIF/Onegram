#ifndef OG_TL_TLRPCCHANNELS_EDITABOUT_DECLARED
#define OG_TL_TLRPCCHANNELS_EDITABOUT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;

@interface TLRPCchannels_editAbout : TLMetaRpc

@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) NSString *about;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCchannels_editAbout$channels_editAbout : TLRPCchannels_editAbout


@end

#endif
