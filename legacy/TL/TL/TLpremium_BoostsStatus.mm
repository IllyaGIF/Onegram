#import "TLpremium_BoostsStatus.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLStatsPercentValue.h"

@implementation TLpremium_BoostsStatus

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

@implementation TLpremium_BoostsStatus$premium_boostsStatus

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4959427aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7aa2581aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLpremium_BoostsStatus$premium_boostsStatus *instance = [[TLpremium_BoostsStatus$premium_boostsStatus alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setLevel:metaObject->getInt32((int32_t)0x7b632f04U)];
    [instance setCurrent_level_boosts:metaObject->getInt32((int32_t)0xcd1f8297U)];
    [instance setBoosts:metaObject->getInt32((int32_t)0x6969bc92U)];
    [instance setGift_boosts:metaObject->getInt32((int32_t)0x8cb8dd1aU)];
    [instance setNext_level_boosts:metaObject->getInt32((int32_t)0x27e10231U)];
    [instance setPremium_audience:metaObject->getObject((int32_t)0x66db7119U)];
    [instance setBoost_url:metaObject->getString((int32_t)0x904ef2acU)];
    [instance setPrepaid_giveaways:metaObject->getArray((int32_t)0x76fd4d8bU)];
    [instance setMy_boost_slots:metaObject->getArray((int32_t)0x85ea31aeU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.level;
        values->insert(std::make_pair((int32_t)0x7b632f04U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.current_level_boosts;
        values->insert(std::make_pair((int32_t)0xcd1f8297U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.boosts;
        values->insert(std::make_pair((int32_t)0x6969bc92U, slot));
    }
    if ((self.flags >> 4) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.gift_boosts;
        values->insert(std::make_pair((int32_t)0x8cb8dd1aU, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.next_level_boosts;
        values->insert(std::make_pair((int32_t)0x27e10231U, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.premium_audience;
        values->insert(std::make_pair((int32_t)0x66db7119U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.boost_url;
        values->insert(std::make_pair((int32_t)0x904ef2acU, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.prepaid_giveaways;
        values->insert(std::make_pair((int32_t)0x76fd4d8bU, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.my_boost_slots;
        values->insert(std::make_pair((int32_t)0x85ea31aeU, slot));
    }
}

@end
