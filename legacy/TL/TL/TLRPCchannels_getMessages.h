#ifndef OG_TL_TLRPCCHANNELS_GETMESSAGES_DECLARED
#define OG_TL_TLRPCCHANNELS_GETMESSAGES_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLmessages_Messages;

@interface TLRPCchannels_getMessages : TLMetaRpc

@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) NSArray *n_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCchannels_getMessages$channels_getMessages : TLRPCchannels_getMessages


@end

#endif
