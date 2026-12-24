#import "TLMaskCoords.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLMaskCoords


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

@implementation TLMaskCoords$maskCoords

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xaed6dbb2U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9ace4a2cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMaskCoords$maskCoords *instance = [[TLMaskCoords$maskCoords alloc] init];
    [instance setN:metaObject->getInt32((int32_t)0x3afcbeb4U)];
    [instance setX:metaObject->getDouble((int32_t)0x274fb0c3U)];
    [instance setY:metaObject->getDouble((int32_t)0xe0a1ce2dU)];
    [instance setZoom:metaObject->getDouble((int32_t)0xa674a1caU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.n;
        values->insert(std::make_pair((int32_t)0x3afcbeb4U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveDouble;
        slot.primitive.doubleValue = self.x;
        values->insert(std::make_pair((int32_t)0x274fb0c3U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveDouble;
        slot.primitive.doubleValue = self.y;
        values->insert(std::make_pair((int32_t)0xe0a1ce2dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveDouble;
        slot.primitive.doubleValue = self.zoom;
        values->insert(std::make_pair((int32_t)0xa674a1caU, slot));
    }
}

@end
