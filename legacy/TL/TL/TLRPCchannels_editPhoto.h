#ifndef OG_TL_TLRPCCHANNELS_EDITPHOTO_DECLARED
#define OG_TL_TLRPCCHANNELS_EDITPHOTO_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputChannel;
@class TLInputChatPhoto;
@class TLUpdates;

@interface TLRPCchannels_editPhoto : TLMetaRpc
@property (retain, nonatomic) TLInputChannel *channel;
@property (retain, nonatomic) TLInputChatPhoto *photo;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCchannels_editPhoto$channels_editPhoto : TLRPCchannels_editPhoto
@end

#endif
