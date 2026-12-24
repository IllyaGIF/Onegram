#import "TLRPCmessages_setChatAvailableReactions.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLChatReactions.h"
#import "TLInputPeer.h"
#import "TLUpdates.h"

@implementation TLRPCmessages_setChatAvailableReactions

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

@implementation TLRPCmessages_setChatAvailableReactions$messages_setChatAvailableReactions

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x864b2581U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x57c93d1aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_setChatAvailableReactions$messages_setChatAvailableReactions *instance = [[TLRPCmessages_setChatAvailableReactions$messages_setChatAvailableReactions alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setAvailable_reactions:metaObject->getObject((int32_t)0x90f293d5U)];
    [instance setReactions_limit:metaObject->getInt32((int32_t)0xf5c511c4U)];
    [instance setPaid_enabled:metaObject->getBool((int32_t)0x1c499486U)];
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
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.available_reactions;
        values->insert(std::make_pair((int32_t)0x90f293d5U, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.reactions_limit;
        values->insert(std::make_pair((int32_t)0xf5c511c4U, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.paid_enabled;
        values->insert(std::make_pair((int32_t)0x1c499486U, slot));
    }
}

@end
