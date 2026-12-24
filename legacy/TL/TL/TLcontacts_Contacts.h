#ifndef OG_TL_TLCONTACTS_CONTACTS_DECLARED
#define OG_TL_TLCONTACTS_CONTACTS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLcontacts_Contacts : NSObject <TLObject>


@end

@interface TLcontacts_Contacts$contacts_contactsNotModified : TLcontacts_Contacts
@end

@interface TLcontacts_Contacts$contacts_contacts : TLcontacts_Contacts
@property (retain, nonatomic) NSArray *contacts;
@property (assign, nonatomic) int32_t saved_count;
@property (retain, nonatomic) NSArray *users;
@end

#endif
