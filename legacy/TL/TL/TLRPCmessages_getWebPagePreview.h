#ifndef OG_TL_TLRPCMESSAGES_GETWEBPAGEPREVIEW_DECLARED
#define OG_TL_TLRPCMESSAGES_GETWEBPAGEPREVIEW_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLMessageMedia;

@interface TLRPCmessages_getWebPagePreview : TLMetaRpc

@property (retain, nonatomic) NSString *message;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_getWebPagePreview$messages_getWebPagePreview : TLRPCmessages_getWebPagePreview


@end

#endif
