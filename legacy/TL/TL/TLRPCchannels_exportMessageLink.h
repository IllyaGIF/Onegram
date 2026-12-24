#ifndef OG_TL_TLRPCCHANNELS_EXPORTMESSAGELINK_DECLARED
#define OG_TL_TLRPCCHANNELS_EXPORTMESSAGELINK_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLExportedMessageLink;
@class TLInputChannel;

@interface TLRPCchannels_exportMessageLink : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputChannel *channel;
@property (assign, nonatomic) int32_t n_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_exportMessageLink$channels_exportMessageLink : TLRPCchannels_exportMessageLink
@end

#endif
