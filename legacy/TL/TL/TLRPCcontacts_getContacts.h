#ifndef OG_TL_TLRPCCONTACTS_GETCONTACTS_DECLARED
#define OG_TL_TLRPCCONTACTS_GETCONTACTS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLcontacts_Contacts;

@interface TLRPCcontacts_getContacts : TLMetaRpc

@property (assign, nonatomic) int64_t n_hash;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCcontacts_getContacts$contacts_getContacts : TLRPCcontacts_getContacts


@end

#endif
