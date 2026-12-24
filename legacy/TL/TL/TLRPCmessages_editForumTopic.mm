#import "TLRPCmessages_editForumTopic.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLUpdates.h"

@implementation TLRPCmessages_editForumTopic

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

@implementation TLRPCmessages_editForumTopic$messages_editForumTopic

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xcecc1134U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2d913547U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_editForumTopic$messages_editForumTopic *instance = [[TLRPCmessages_editForumTopic$messages_editForumTopic alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setTopic_id:metaObject->getInt32((int32_t)0x94e705ecU)];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
    [instance setIcon_emoji_id:metaObject->getInt64((int32_t)0xf0d8e82dU)];
    [instance setClosed:metaObject->getBool((int32_t)0x267b9317U)];
    [instance setHidden:metaObject->getBool((int32_t)0x42a54c9fU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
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
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.icon_emoji_id;
        values->insert(std::make_pair((int32_t)0xf0d8e82dU, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.closed;
        values->insert(std::make_pair((int32_t)0x267b9317U, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.hidden;
        values->insert(std::make_pair((int32_t)0x42a54c9fU, slot));
    }
}

@end
