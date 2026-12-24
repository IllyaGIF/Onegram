#import "TLGeoPoint.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLGeoPlaceName.h"

@implementation TLGeoPoint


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

@implementation TLGeoPoint$geoPointEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1117dd5fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8fc1c3efU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLGeoPoint$geoPointEmpty *instance = [[TLGeoPoint$geoPointEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLGeoPoint$geoPoint

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x296f104U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x94efe0d2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLGeoPoint$geoPoint *instance = [[TLGeoPoint$geoPoint alloc] init];
    [instance setN_long:metaObject->getDouble((int32_t)0x682f3647U)];
    [instance setLat:metaObject->getDouble((int32_t)0x8161c7a1U)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveDouble;
        slot.primitive.doubleValue = self.n_long;
        values->insert(std::make_pair((int32_t)0x682f3647U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveDouble;
        slot.primitive.doubleValue = self.lat;
        values->insert(std::make_pair((int32_t)0x8161c7a1U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
}

@end

@implementation TLGeoPoint$geoPlace

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6e9e21caU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x65f82adeU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLGeoPoint$geoPlace *instance = [[TLGeoPoint$geoPlace alloc] init];
    [instance setN_long:metaObject->getDouble((int32_t)0x682f3647U)];
    [instance setLat:metaObject->getDouble((int32_t)0x8161c7a1U)];
    [instance setName:metaObject->getObject((int32_t)0x798b364aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveDouble;
        slot.primitive.doubleValue = self.n_long;
        values->insert(std::make_pair((int32_t)0x682f3647U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveDouble;
        slot.primitive.doubleValue = self.lat;
        values->insert(std::make_pair((int32_t)0x8161c7a1U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.name;
        values->insert(std::make_pair((int32_t)0x798b364aU, slot));
    }
}

@end
