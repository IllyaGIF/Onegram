#import "TLStatsDateRangeDays.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLStatsDateRangeDays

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

@implementation TLStatsDateRangeDays$statsDateRangeDays

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb637edafU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x93f82893U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLStatsDateRangeDays$statsDateRangeDays *instance = [[TLStatsDateRangeDays$statsDateRangeDays alloc] init];
    [instance setMin_date:metaObject->getInt32((int32_t)0x5d407234U)];
    [instance setMax_date:metaObject->getInt32((int32_t)0xf4d47b51U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.min_date;
        values->insert(std::make_pair((int32_t)0x5d407234U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.max_date;
        values->insert(std::make_pair((int32_t)0xf4d47b51U, slot));
    }
}

@end
