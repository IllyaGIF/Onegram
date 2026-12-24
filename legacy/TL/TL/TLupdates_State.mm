#import "TLupdates_State.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLupdates_State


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

@implementation TLupdates_State$updates_state

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa56c2a3eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x27cd12fdU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLupdates_State$updates_state *instance = [[TLupdates_State$updates_state alloc] init];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    [instance setQts:metaObject->getInt32((int32_t)0x3c528e55U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setSeq:metaObject->getInt32((int32_t)0xc769ed79U)];
    [instance setUnread_count:metaObject->getInt32((int32_t)0xa6b586beU)];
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
        slot.primitive.int32Value = self.qts;
        values->insert(std::make_pair((int32_t)0x3c528e55U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.seq;
        values->insert(std::make_pair((int32_t)0xc769ed79U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.unread_count;
        values->insert(std::make_pair((int32_t)0xa6b586beU, slot));
    }
}

@end
