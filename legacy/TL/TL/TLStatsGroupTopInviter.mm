#import "TLStatsGroupTopInviter.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLStatsGroupTopInviter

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

@implementation TLStatsGroupTopInviter$statsGroupTopInviter

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x535f779dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4179e7b7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLStatsGroupTopInviter$statsGroupTopInviter *instance = [[TLStatsGroupTopInviter$statsGroupTopInviter alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setInvitations:metaObject->getInt32((int32_t)0x275b38b5U)];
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
        slot.primitive.int32Value = self.invitations;
        values->insert(std::make_pair((int32_t)0x275b38b5U, slot));
    }
}

@end
