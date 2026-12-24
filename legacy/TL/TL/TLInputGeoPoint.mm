#import "TLInputGeoPoint.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLInputGeoPoint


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

@implementation TLInputGeoPoint$inputGeoPointEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe4c123d6U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbdde1e02U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputGeoPoint$inputGeoPointEmpty *instance = [[TLInputGeoPoint$inputGeoPointEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLInputGeoPoint$inputGeoPoint

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf3b7acc9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x90c5b4ecU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputGeoPoint$inputGeoPoint *instance = [[TLInputGeoPoint$inputGeoPoint alloc] init];
    [instance setLat:metaObject->getDouble((int32_t)0x8161c7a1U)];
    [instance setN_long:metaObject->getDouble((int32_t)0x682f3647U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveDouble;
        slot.primitive.doubleValue = self.lat;
        values->insert(std::make_pair((int32_t)0x8161c7a1U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveDouble;
        slot.primitive.doubleValue = self.n_long;
        values->insert(std::make_pair((int32_t)0x682f3647U, slot));
    }
}

@end
