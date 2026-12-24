#import "TLmessages_AffectedMessages.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLmessages_AffectedMessages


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

@implementation TLmessages_AffectedMessages$messages_affectedMessages

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x84d19185U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf5212ff2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_AffectedMessages$messages_affectedMessages *instance = [[TLmessages_AffectedMessages$messages_affectedMessages alloc] init];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    [instance setPts_count:metaObject->getInt32((int32_t)0x4ad9fe06U)];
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
}

@end
