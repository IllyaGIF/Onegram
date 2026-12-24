#import "TLPostAddress.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLPostAddress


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

@implementation TLPostAddress$postAddress

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1e8caaebU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x717ef6b0U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPostAddress$postAddress *instance = [[TLPostAddress$postAddress alloc] init];
    [instance setStreet_line1:metaObject->getString((int32_t)0xa7374fffU)];
    [instance setStreet_line2:metaObject->getString((int32_t)0xf1878ba4U)];
    [instance setCity:metaObject->getString((int32_t)0x11a65cebU)];
    [instance setState:metaObject->getString((int32_t)0x449b9b4eU)];
    [instance setCountry_iso2:metaObject->getString((int32_t)0x81e9949eU)];
    [instance setPost_code:metaObject->getString((int32_t)0x75b7bb12U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.street_line1;
        values->insert(std::make_pair((int32_t)0xa7374fffU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.street_line2;
        values->insert(std::make_pair((int32_t)0xf1878ba4U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.city;
        values->insert(std::make_pair((int32_t)0x11a65cebU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.state;
        values->insert(std::make_pair((int32_t)0x449b9b4eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.country_iso2;
        values->insert(std::make_pair((int32_t)0x81e9949eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.post_code;
        values->insert(std::make_pair((int32_t)0x75b7bb12U, slot));
    }
}

@end
