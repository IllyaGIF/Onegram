#ifndef OG_TL_TLCONTACTS_IMPORTEDCONTACTS_DECLARED
#define OG_TL_TLCONTACTS_IMPORTEDCONTACTS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLcontacts_ImportedContacts : NSObject <TLObject>

@property (retain, nonatomic) NSArray *imported;
@property (retain, nonatomic) NSArray *popular_invites;
@property (retain, nonatomic) NSArray *retry_contacts;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLcontacts_ImportedContacts$contacts_importedContacts : TLcontacts_ImportedContacts
@end

#endif
