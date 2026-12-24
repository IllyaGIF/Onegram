#import "TLRPCphone_editGroupCallParticipant.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputGroupCall.h"
#import "TLInputPeer.h"
#import "TLUpdates.h"

@implementation TLRPCphone_editGroupCallParticipant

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

@implementation TLRPCphone_editGroupCallParticipant$phone_editGroupCallParticipant

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa5273abfU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x59fc7a4fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_editGroupCallParticipant$phone_editGroupCallParticipant *instance = [[TLRPCphone_editGroupCallParticipant$phone_editGroupCallParticipant alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
    [instance setParticipant:metaObject->getObject((int32_t)0x837816d4U)];
    [instance setMuted:metaObject->getBool((int32_t)0x26e564e6U)];
    [instance setVolume:metaObject->getInt32((int32_t)0x1caf8071U)];
    [instance setRaise_hand:metaObject->getBool((int32_t)0xd9d78515U)];
    [instance setVideo_stopped:metaObject->getBool((int32_t)0x13ba7901U)];
    [instance setVideo_paused:metaObject->getBool((int32_t)0xa0519f9cU)];
    [instance setPresentation_paused:metaObject->getBool((int32_t)0xb101d3abU)];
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
        slot.nativeObject = self.call;
        values->insert(std::make_pair((int32_t)0xd4cc3434U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.participant;
        values->insert(std::make_pair((int32_t)0x837816d4U, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.muted;
        values->insert(std::make_pair((int32_t)0x26e564e6U, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.volume;
        values->insert(std::make_pair((int32_t)0x1caf8071U, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.raise_hand;
        values->insert(std::make_pair((int32_t)0xd9d78515U, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.video_stopped;
        values->insert(std::make_pair((int32_t)0x13ba7901U, slot));
    }
    if ((self.flags >> 4) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.video_paused;
        values->insert(std::make_pair((int32_t)0xa0519f9cU, slot));
    }
    if ((self.flags >> 5) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.presentation_paused;
        values->insert(std::make_pair((int32_t)0xb101d3abU, slot));
    }
}

@end
