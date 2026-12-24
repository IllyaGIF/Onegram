#import "TLStarsSubscriptionPricing.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLStarsSubscriptionPricing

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

@implementation TLStarsSubscriptionPricing$starsSubscriptionPricing

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5416d58U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2fad64feU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLStarsSubscriptionPricing$starsSubscriptionPricing *instance = [[TLStarsSubscriptionPricing$starsSubscriptionPricing alloc] init];
    [instance setPeriod:metaObject->getInt32((int32_t)0xc19ffb71U)];
    [instance setAmount:metaObject->getInt64((int32_t)0x5d37edafU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.period;
        values->insert(std::make_pair((int32_t)0xc19ffb71U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.amount;
        values->insert(std::make_pair((int32_t)0x5d37edafU, slot));
    }
}

@end
