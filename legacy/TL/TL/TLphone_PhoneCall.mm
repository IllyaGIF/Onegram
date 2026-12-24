#import "TLphone_PhoneCall.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLPhoneCall.h"

@implementation TLphone_PhoneCall


- (int32_t)TLconstructorSignature
{
    return 0;
}

- (int32_t)TLconstructorName
{
    return 0;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLphone_PhoneCall$phone_phoneCall *container = [[TLphone_PhoneCall$phone_phoneCall alloc] init];
    NSArray *users = metaObject->getArray((int32_t)0x933e5ff3U);
    [container setPhone_call:metaObject->getObject((int32_t)0x77bcd691U)];
    [container setUsers:users != nil ? users : [NSArray array]];
    return container;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}


@end

@implementation TLphone_PhoneCall$phone_phoneCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xec82e140U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x6f2d94b4U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLphone_PhoneCall$phone_phoneCall *instance = [[TLphone_PhoneCall$phone_phoneCall alloc] init];
    [instance setPhone_call:metaObject->getObject((int32_t)0x77bcd691U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.phone_call;
        values->insert(std::make_pair((int32_t)0x77bcd691U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end
