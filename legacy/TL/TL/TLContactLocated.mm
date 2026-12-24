#import "TLContactLocated.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLGeoPoint.h"

@implementation TLContactLocated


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

@implementation TLContactLocated$contactLocated

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe144acafU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1ab68184U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLContactLocated$contactLocated *instance = [[TLContactLocated$contactLocated alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setLocation:metaObject->getObject((int32_t)0x504a1f06U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setDistance:metaObject->getInt32((int32_t)0xba1de8e4U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.location;
        values->insert(std::make_pair((int32_t)0x504a1f06U, slot));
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
        slot.primitive.int32Value = self.distance;
        values->insert(std::make_pair((int32_t)0xba1de8e4U, slot));
    }
}

@end

@implementation TLContactLocated$contactLocatedPreview

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc1257157U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x86dfd42dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLContactLocated$contactLocatedPreview *instance = [[TLContactLocated$contactLocatedPreview alloc] init];
    [instance setN_hash:metaObject->getString((int32_t)0xc152e470U)];
    [instance setHidden:metaObject->getBool((int32_t)0x42a54c9fU)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setDistance:metaObject->getInt32((int32_t)0xba1de8e4U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.n_hash;
        values->insert(std::make_pair((int32_t)0xc152e470U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.hidden;
        values->insert(std::make_pair((int32_t)0x42a54c9fU, slot));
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
        slot.primitive.int32Value = self.distance;
        values->insert(std::make_pair((int32_t)0xba1de8e4U, slot));
    }
}

@end

