#import "TLPostInteractionCounters.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLPostInteractionCounters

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

@implementation TLPostInteractionCounters$postInteractionCountersMessage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe7058e7fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xcc2802a2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPostInteractionCounters$postInteractionCountersMessage *instance = [[TLPostInteractionCounters$postInteractionCountersMessage alloc] init];
    [instance setMsg_id:metaObject->getInt32((int32_t)0xf1cc383fU)];
    [instance setViews:metaObject->getInt32((int32_t)0xe59deddfU)];
    [instance setForwards:metaObject->getInt32((int32_t)0x4b74fcd5U)];
    [instance setReactions:metaObject->getInt32((int32_t)0xfba6d409U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.msg_id;
        values->insert(std::make_pair((int32_t)0xf1cc383fU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.views;
        values->insert(std::make_pair((int32_t)0xe59deddfU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.forwards;
        values->insert(std::make_pair((int32_t)0x4b74fcd5U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.reactions;
        values->insert(std::make_pair((int32_t)0xfba6d409U, slot));
    }
}

@end

@implementation TLPostInteractionCounters$postInteractionCountersStory

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8a480e27U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4248700dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPostInteractionCounters$postInteractionCountersStory *instance = [[TLPostInteractionCounters$postInteractionCountersStory alloc] init];
    [instance setStory_id:metaObject->getInt32((int32_t)0xdf4101a0U)];
    [instance setViews:metaObject->getInt32((int32_t)0xe59deddfU)];
    [instance setForwards:metaObject->getInt32((int32_t)0x4b74fcd5U)];
    [instance setReactions:metaObject->getInt32((int32_t)0xfba6d409U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.story_id;
        values->insert(std::make_pair((int32_t)0xdf4101a0U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.views;
        values->insert(std::make_pair((int32_t)0xe59deddfU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.forwards;
        values->insert(std::make_pair((int32_t)0x4b74fcd5U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.reactions;
        values->insert(std::make_pair((int32_t)0xfba6d409U, slot));
    }
}

@end
