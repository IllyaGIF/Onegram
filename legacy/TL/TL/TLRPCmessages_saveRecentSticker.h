#ifndef OG_TL_TLRPCMESSAGES_SAVERECENTSTICKER_DECLARED
#define OG_TL_TLRPCMESSAGES_SAVERECENTSTICKER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputDocument;

@interface TLRPCmessages_saveRecentSticker : TLMetaRpc

@property (retain, nonatomic) TLInputDocument *n_id;
@property (assign, nonatomic) bool unsave;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_saveRecentSticker$messages_saveRecentSticker : TLRPCmessages_saveRecentSticker


@end

#endif
