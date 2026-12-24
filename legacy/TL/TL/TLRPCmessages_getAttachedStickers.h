#ifndef OG_TL_TLRPCMESSAGES_GETATTACHEDSTICKERS_DECLARED
#define OG_TL_TLRPCMESSAGES_GETATTACHEDSTICKERS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputStickeredMedia;

@interface TLRPCmessages_getAttachedStickers : TLMetaRpc
@property (retain, nonatomic) TLInputStickeredMedia *media;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_getAttachedStickers$messages_getAttachedStickers : TLRPCmessages_getAttachedStickers
@end

#endif
