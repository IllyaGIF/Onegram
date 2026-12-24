#ifndef OG_TL_TLRPCCHANNELS_UPDATEUSERNAME_DECLARED
#define OG_TL_TLRPCCHANNELS_UPDATEUSERNAME_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;

@interface TLRPCchannels_updateUsername : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) NSString *username;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_updateUsername$channels_updateUsername : TLRPCchannels_updateUsername
@end

#endif
