#import "TLStatsGroupTopPoster.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLStatsGroupTopPoster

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

@implementation TLStatsGroupTopPoster$statsGroupTopPoster

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9d04af9bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x942f242cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLStatsGroupTopPoster$statsGroupTopPoster *instance = [[TLStatsGroupTopPoster$statsGroupTopPoster alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setMessages:metaObject->getInt32((int32_t)0x8c97b94fU)];
    [instance setAvg_chars:metaObject->getInt32((int32_t)0x916aaf56U)];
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
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.messages;
        values->insert(std::make_pair((int32_t)0x8c97b94fU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.avg_chars;
        values->insert(std::make_pair((int32_t)0x916aaf56U, slot));
    }
}

@end
