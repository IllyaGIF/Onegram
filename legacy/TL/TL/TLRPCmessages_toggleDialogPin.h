#ifndef OG_TL_TLRPCMESSAGES_TOGGLEDIALOGPIN_DECLARED
#define OG_TL_TLRPCMESSAGES_TOGGLEDIALOGPIN_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputDialogPeer;

@interface TLRPCmessages_toggleDialogPin : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputDialogPeer *peer;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_toggleDialogPin$messages_toggleDialogPin : TLRPCmessages_toggleDialogPin
@end

#endif
