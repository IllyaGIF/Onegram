#import "TLRPCcontacts_importContacts.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLcontacts_ImportedContacts.h"

@implementation TLRPCcontacts_importContacts

- (int)layerVersion
{
    return 71;
}

- (int)impliedResponseSignature
{
    return (int)0x77d01c3bU;
}

- (Class)responseClass
{
    return [TLcontacts_ImportedContacts class];
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (int32_t)TLconstructorName
{
    return 0;
}

- (int32_t)TLconstructorSignature
{
    return 0;
}

@end

@implementation TLRPCcontacts_importContacts$contacts_importContacts

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2c800be5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x91f82313U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCcontacts_importContacts$contacts_importContacts *instance = [[TLRPCcontacts_importContacts$contacts_importContacts alloc] init];
    [instance setContacts:metaObject->getArray((int32_t)0x48dc7107U)];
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
}

@end
