#import "TLBoost.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLBoost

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

@implementation TLBoost$boost

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4b3e14d6U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xdb233666U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLBoost$boost *instance = [[TLBoost$boost alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setN_id:metaObject->getString((int32_t)0x7a5601fbU)];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setGiveaway_msg_id:metaObject->getInt32((int32_t)0xa77de6f5U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setExpires:metaObject->getInt32((int32_t)0x4743fb6bU)];
    [instance setUsed_gift_slug:metaObject->getString((int32_t)0x16d211e5U)];
    [instance setMultiplier:metaObject->getInt32((int32_t)0xd0c27929U)];
    [instance setStars:metaObject->getInt64((int32_t)0x701c16a6U)];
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
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.giveaway_msg_id;
        values->insert(std::make_pair((int32_t)0xa77de6f5U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.expires;
        values->insert(std::make_pair((int32_t)0x4743fb6bU, slot));
    }
    if ((self.flags >> 4) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.used_gift_slug;
        values->insert(std::make_pair((int32_t)0x16d211e5U, slot));
    }
    if ((self.flags >> 5) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.multiplier;
        values->insert(std::make_pair((int32_t)0xd0c27929U, slot));
    }
    if ((self.flags >> 6) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.stars;
        values->insert(std::make_pair((int32_t)0x701c16a6U, slot));
    }
}

@end
