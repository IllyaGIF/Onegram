#import "TLRPCmessages_updatePinnedForumTopic.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLUpdates.h"

@implementation TLRPCmessages_updatePinnedForumTopic

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLUpdates class];
}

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

@implementation TLRPCmessages_updatePinnedForumTopic$messages_updatePinnedForumTopic

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x175df251U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x66c0417bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_updatePinnedForumTopic$messages_updatePinnedForumTopic *instance = [[TLRPCmessages_updatePinnedForumTopic$messages_updatePinnedForumTopic alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setTopic_id:metaObject->getInt32((int32_t)0x94e705ecU)];
    [instance setPinned:metaObject->getBool((int32_t)0x9d7adfb1U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.peer;
        values->insert(std::make_pair((int32_t)0x9344c37dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.topic_id;
        values->insert(std::make_pair((int32_t)0x94e705ecU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.pinned;
        values->insert(std::make_pair((int32_t)0x9d7adfb1U, slot));
    }
}

@end
