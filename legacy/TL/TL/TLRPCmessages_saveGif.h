#ifndef OG_TL_TLRPCMESSAGES_SAVEGIF_DECLARED
#define OG_TL_TLRPCMESSAGES_SAVEGIF_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputDocument;

@interface TLRPCmessages_saveGif : TLMetaRpc
@property (retain, nonatomic) TLInputDocument *n_id;
@property (assign, nonatomic) bool unsave;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_saveGif$messages_saveGif : TLRPCmessages_saveGif
@end

#endif
