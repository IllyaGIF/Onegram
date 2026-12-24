#import "TLmessages_AffectedHistory.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLmessages_AffectedHistory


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

@implementation TLmessages_AffectedHistory$messages_affectedHistory

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb45c69d1U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xef024466U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_AffectedHistory$messages_affectedHistory *instance = [[TLmessages_AffectedHistory$messages_affectedHistory alloc] init];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    [instance setPts_count:metaObject->getInt32((int32_t)0x4ad9fe06U)];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts_count;
        values->insert(std::make_pair((int32_t)0x4ad9fe06U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
}

@end
