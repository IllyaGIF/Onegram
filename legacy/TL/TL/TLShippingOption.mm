#import "TLShippingOption.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLShippingOption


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

@implementation TLShippingOption$shippingOption

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb6213cdfU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8fb043b0U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLShippingOption$shippingOption *instance = [[TLShippingOption$shippingOption alloc] init];
    [instance setN_id:metaObject->getString((int32_t)0x7a5601fbU)];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
    [instance setPrices:metaObject->getArray((int32_t)0x258944acU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.prices;
        values->insert(std::make_pair((int32_t)0x258944acU, slot));
    }
}

@end
