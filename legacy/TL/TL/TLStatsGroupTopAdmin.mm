#import "TLStatsGroupTopAdmin.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLStatsGroupTopAdmin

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

@implementation TLStatsGroupTopAdmin$statsGroupTopAdmin

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd7584c87U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x88c5335fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLStatsGroupTopAdmin$statsGroupTopAdmin *instance = [[TLStatsGroupTopAdmin$statsGroupTopAdmin alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setDeleted:metaObject->getInt32((int32_t)0x5eefff21U)];
    [instance setKicked:metaObject->getInt32((int32_t)0x3c9cf6e6U)];
    [instance setBanned:metaObject->getInt32((int32_t)0x6a383908U)];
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
        slot.primitive.int32Value = self.deleted;
        values->insert(std::make_pair((int32_t)0x5eefff21U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.kicked;
        values->insert(std::make_pair((int32_t)0x3c9cf6e6U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.banned;
        values->insert(std::make_pair((int32_t)0x6a383908U, slot));
    }
}

@end
