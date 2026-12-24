#ifndef OG_TL_TLRPCCONTACTS_IMPORTCONTACTS_DECLARED
#define OG_TL_TLRPCCONTACTS_IMPORTCONTACTS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLcontacts_ImportedContacts;

@interface TLRPCcontacts_importContacts : TLMetaRpc
@property (retain, nonatomic) NSArray *contacts;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCcontacts_importContacts$contacts_importContacts : TLRPCcontacts_importContacts
@end

#endif
