#import "TLStatsAbsValueAndPrev.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLStatsAbsValueAndPrev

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

@implementation TLStatsAbsValueAndPrev$statsAbsValueAndPrev

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xcb43acdeU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x48e775bbU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLStatsAbsValueAndPrev$statsAbsValueAndPrev *instance = [[TLStatsAbsValueAndPrev$statsAbsValueAndPrev alloc] init];
    [instance setCurrent:metaObject->getDouble((int32_t)0x4f40db43U)];
    [instance setPrevious:metaObject->getDouble((int32_t)0x34505af2U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveDouble;
        slot.primitive.doubleValue = self.current;
        values->insert(std::make_pair((int32_t)0x4f40db43U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveDouble;
        slot.primitive.doubleValue = self.previous;
        values->insert(std::make_pair((int32_t)0x34505af2U, slot));
    }
}

@end
