#ifndef OG_TL_TLRPCCONTACTS_GETSUGGESTED_DECLARED
#define OG_TL_TLRPCCONTACTS_GETSUGGESTED_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLcontacts_Suggested;

@interface TLRPCcontacts_getSuggested : TLMetaRpc

@property (assign, nonatomic) int32_t limit;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCcontacts_getSuggested$contacts_getSuggested : TLRPCcontacts_getSuggested


@end

#endif
