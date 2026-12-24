#import "TLPrepaidGiveaway.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLPrepaidGiveaway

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

@implementation TLPrepaidGiveaway$prepaidGiveaway

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb2539d54U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd0e285e7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPrepaidGiveaway$prepaidGiveaway *instance = [[TLPrepaidGiveaway$prepaidGiveaway alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setMonths:metaObject->getInt32((int32_t)0xc3f6b2ebU)];
    [instance setQuantity:metaObject->getInt32((int32_t)0x2111ad5cU)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.months;
        values->insert(std::make_pair((int32_t)0xc3f6b2ebU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.quantity;
        values->insert(std::make_pair((int32_t)0x2111ad5cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
}

@end

@implementation TLPrepaidGiveaway$prepaidStarsGiveaway

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9a9d77e0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xed5387cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPrepaidGiveaway$prepaidStarsGiveaway *instance = [[TLPrepaidGiveaway$prepaidStarsGiveaway alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setStars:metaObject->getInt64((int32_t)0x701c16a6U)];
    [instance setQuantity:metaObject->getInt32((int32_t)0x2111ad5cU)];
    [instance setBoosts:metaObject->getInt32((int32_t)0x6969bc92U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.stars;
        values->insert(std::make_pair((int32_t)0x701c16a6U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.quantity;
        values->insert(std::make_pair((int32_t)0x2111ad5cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.boosts;
        values->insert(std::make_pair((int32_t)0x6969bc92U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
}

@end
