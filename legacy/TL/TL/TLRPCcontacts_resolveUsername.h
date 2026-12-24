#ifndef OG_TL_TLRPCCONTACTS_RESOLVEUSERNAME_DECLARED
#define OG_TL_TLRPCCONTACTS_RESOLVEUSERNAME_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLcontacts_ResolvedPeer;

@interface TLRPCcontacts_resolveUsername : TLMetaRpc

@property (retain, nonatomic) NSString *username;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCcontacts_resolveUsername$contacts_resolveUsername : TLRPCcontacts_resolveUsername


@end

#endif
