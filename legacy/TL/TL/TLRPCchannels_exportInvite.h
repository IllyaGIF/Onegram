#ifndef OG_TL_TLRPCCHANNELS_EXPORTINVITE_DECLARED
#define OG_TL_TLRPCCHANNELS_EXPORTINVITE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLExportedChatInvite;

@interface TLRPCchannels_exportInvite : TLMetaRpc

@property (retain, nonatomic) TLInputChannel *channel;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCchannels_exportInvite$channels_exportInvite : TLRPCchannels_exportInvite


@end

#endif
