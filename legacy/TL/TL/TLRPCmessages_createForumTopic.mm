#import "TLRPCmessages_createForumTopic.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLUpdates.h"

@implementation TLRPCmessages_createForumTopic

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

@implementation TLRPCmessages_createForumTopic$messages_createForumTopic

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2f98c3d5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf1a6ac7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_createForumTopic$messages_createForumTopic *instance = [[TLRPCmessages_createForumTopic$messages_createForumTopic alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
    [instance setIcon_color:metaObject->getInt32((int32_t)0x1e09d78cU)];
    [instance setIcon_emoji_id:metaObject->getInt64((int32_t)0xf0d8e82dU)];
    [instance setRandom_id:metaObject->getInt64((int32_t)0xca5a160aU)];
    [instance setSend_as:metaObject->getObject((int32_t)0x413bc960U)];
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
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.icon_color;
        values->insert(std::make_pair((int32_t)0x1e09d78cU, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.icon_emoji_id;
        values->insert(std::make_pair((int32_t)0xf0d8e82dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.random_id;
        values->insert(std::make_pair((int32_t)0xca5a160aU, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.send_as;
        values->insert(std::make_pair((int32_t)0x413bc960U, slot));
    }
}

@end
