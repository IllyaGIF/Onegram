#ifndef OG_TL_TLRPCMESSAGES_GETSTICKERS_DECLARED
#define OG_TL_TLRPCMESSAGES_GETSTICKERS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLmessages_Stickers;

@interface TLRPCmessages_getStickers : TLMetaRpc

@property (retain, nonatomic) NSString *emoticon;
@property (nonatomic, assign) int32_t n_hash;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_getStickers$messages_getStickers : TLRPCmessages_getStickers


@end

#endif
