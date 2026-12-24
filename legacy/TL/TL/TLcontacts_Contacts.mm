#import "TLcontacts_Contacts.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLcontacts_Contacts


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

@implementation TLcontacts_Contacts$contacts_contactsNotModified

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb74ba9d2U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x17d85a83U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLcontacts_Contacts$contacts_contactsNotModified *instance = [[TLcontacts_Contacts$contacts_contactsNotModified alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLcontacts_Contacts$contacts_contacts

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xeae87e42U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1eb2e51bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLcontacts_Contacts$contacts_contacts *instance = [[TLcontacts_Contacts$contacts_contacts alloc] init];
    [instance setContacts:metaObject->getArray((int32_t)0x48dc7107U)];
    [instance setSaved_count:metaObject->getInt32((int32_t)0xce0590f1U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.contacts;
        values->insert(std::make_pair((int32_t)0x48dc7107U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.saved_count;
        values->insert(std::make_pair((int32_t)0xce0590f1U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end
