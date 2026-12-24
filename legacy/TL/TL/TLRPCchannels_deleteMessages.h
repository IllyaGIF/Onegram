#ifndef OG_TL_TLRPCCHANNELS_DELETEMESSAGES_DECLARED
#define OG_TL_TLRPCCHANNELS_DELETEMESSAGES_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLmessages_AffectedMessages;

@interface TLRPCchannels_deleteMessages : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) NSArray *n_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_deleteMessages$channels_deleteMessages : TLRPCchannels_deleteMessages
@end

#endif
