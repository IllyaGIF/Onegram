#import "TLStatsPercentValue.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLStatsPercentValue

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

@implementation TLStatsPercentValue$statsPercentValue

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xcbce2fe0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x70bc6c7aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLStatsPercentValue$statsPercentValue *instance = [[TLStatsPercentValue$statsPercentValue alloc] init];
    [instance setPart:metaObject->getDouble((int32_t)0x591983a0U)];
    [instance setTotal:metaObject->getDouble((int32_t)0x8265c81cU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveDouble;
        slot.primitive.doubleValue = self.part;
        values->insert(std::make_pair((int32_t)0x591983a0U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveDouble;
        slot.primitive.doubleValue = self.total;
        values->insert(std::make_pair((int32_t)0x8265c81cU, slot));
    }
}

@end
