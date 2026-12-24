#ifndef OG_TL_TLRPCMESSAGES_FAVESTICKER_DECLARED
#define OG_TL_TLRPCMESSAGES_FAVESTICKER_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputDocument;

@interface TLRPCmessages_faveSticker : TLMetaRpc
@property (retain, nonatomic) TLInputDocument *n_id;
@property (assign, nonatomic) bool unfave;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_faveSticker$messages_faveSticker : TLRPCmessages_faveSticker
@end

#endif
