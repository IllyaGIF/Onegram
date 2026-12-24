#ifndef OG_TL_TLRPCMESSAGES_UPLOADMEDIA_DECLARED
#define OG_TL_TLRPCMESSAGES_UPLOADMEDIA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLInputMedia;

@interface TLRPCmessages_uploadMedia : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) TLInputMedia *media;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_uploadMedia$messages_uploadMedia : TLRPCmessages_uploadMedia


@end

#endif
