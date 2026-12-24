#ifndef OG_TL_TLRPCMESSAGES_IMPORTCHATINVITE_DECLARED
#define OG_TL_TLRPCMESSAGES_IMPORTCHATINVITE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLUpdates;

@interface TLRPCmessages_importChatInvite : TLMetaRpc

@property (retain, nonatomic) NSString *n_hash;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_importChatInvite$messages_importChatInvite : TLRPCmessages_importChatInvite


@end

#endif
