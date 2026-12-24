#ifndef OG_TL_TLRPCCONTACTS_SEARCH_DECLARED
#define OG_TL_TLRPCCONTACTS_SEARCH_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLcontacts_Found;

@interface TLRPCcontacts_search : TLMetaRpc

@property (retain, nonatomic) NSString *q;
@property (assign, nonatomic) int32_t limit;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCcontacts_search$contacts_search : TLRPCcontacts_search


@end

#endif
