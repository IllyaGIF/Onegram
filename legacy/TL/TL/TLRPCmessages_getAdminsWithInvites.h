#ifndef OG_TL_TLRPCMESSAGES_GETADMINSWITHINVITES_DECLARED
#define OG_TL_TLRPCMESSAGES_GETADMINSWITHINVITES_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLmessages_ChatAdminsWithInvites;

@interface TLRPCmessages_getAdminsWithInvites : TLMetaRpc
@property (retain, nonatomic) TLInputPeer *peer;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_getAdminsWithInvites$messages_getAdminsWithInvites : TLRPCmessages_getAdminsWithInvites
@end

#endif
