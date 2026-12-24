#ifndef OG_TL_TLRPCCHANNELS_READMESSAGECONTENTS_DECLARED
#define OG_TL_TLRPCCHANNELS_READMESSAGECONTENTS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;

@interface TLRPCchannels_readMessageContents : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) NSArray *n_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_readMessageContents$channels_readMessageContents : TLRPCchannels_readMessageContents
@end

#endif
