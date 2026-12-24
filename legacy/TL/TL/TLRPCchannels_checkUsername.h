#ifndef OG_TL_TLRPCCHANNELS_CHECKUSERNAME_DECLARED
#define OG_TL_TLRPCCHANNELS_CHECKUSERNAME_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;

@interface TLRPCchannels_checkUsername : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) NSString *username;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_checkUsername$channels_checkUsername : TLRPCchannels_checkUsername
@end

#endif
