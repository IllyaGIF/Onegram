#ifndef OG_TL_TLRPCMESSAGES_GETWEBPAGE_DECLARED
#define OG_TL_TLRPCMESSAGES_GETWEBPAGE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLWebPage;

@interface TLRPCmessages_getWebPage : TLMetaRpc

@property (retain, nonatomic) NSString *url;
@property (assign, nonatomic) int32_t n_hash;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_getWebPage$messages_getWebPage : TLRPCmessages_getWebPage


@end

#endif
