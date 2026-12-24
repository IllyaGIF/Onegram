#import "TLNearestDc.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLNearestDc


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

@implementation TLNearestDc$nearestDc

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8e1a1775U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe44a03edU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLNearestDc$nearestDc *instance = [[TLNearestDc$nearestDc alloc] init];
    [instance setCountry:metaObject->getString((int32_t)0xbf857ba3U)];
    [instance setThis_dc:metaObject->getInt32((int32_t)0x1b29ec36U)];
    [instance setNearest_dc:metaObject->getInt32((int32_t)0x20f5dbeU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.country;
        values->insert(std::make_pair((int32_t)0xbf857ba3U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.this_dc;
        values->insert(std::make_pair((int32_t)0x1b29ec36U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.nearest_dc;
        values->insert(std::make_pair((int32_t)0x20f5dbeU, slot));
    }
}

@end
