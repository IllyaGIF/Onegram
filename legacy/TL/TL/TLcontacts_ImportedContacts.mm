#import "TLcontacts_ImportedContacts.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLcontacts_ImportedContacts


- (int32_t)TLconstructorSignature
{
    return 0;
}

- (int32_t)TLconstructorName
{
    return 0;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}


@end

@implementation TLcontacts_ImportedContacts$contacts_importedContacts

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x77d01c3bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xca675ec3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLcontacts_ImportedContacts$contacts_importedContacts *instance = [[TLcontacts_ImportedContacts$contacts_importedContacts alloc] init];
    [instance setImported:metaObject->getArray((int32_t)0xbdf8ab20U)];
    [instance setPopular_invites:metaObject->getArray((int32_t)0xa1ffd45U)];
    [instance setRetry_contacts:metaObject->getArray((int32_t)0x22de4fccU)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.imported;
        values->insert(std::make_pair((int32_t)0xbdf8ab20U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.popular_invites;
        values->insert(std::make_pair((int32_t)0xa1ffd45U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.retry_contacts;
        values->insert(std::make_pair((int32_t)0x22de4fccU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end
