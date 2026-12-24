#import "TLGroupCallParticipant.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLGroupCallParticipantVideo.h"
#import "TLPeer.h"

@implementation TLGroupCallParticipant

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

@implementation TLGroupCallParticipant$groupCallParticipant

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2a3dc7acU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x12c4c895U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLGroupCallParticipant$groupCallParticipant *instance = [[TLGroupCallParticipant$groupCallParticipant alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setActive_date:metaObject->getInt32((int32_t)0x34490c3cU)];
    [instance setSource:metaObject->getInt32((int32_t)0xfa8e474aU)];
    [instance setVolume:metaObject->getInt32((int32_t)0x1caf8071U)];
    [instance setAbout:metaObject->getString((int32_t)0xdf4f0b19U)];
    [instance setRaise_hand_rating:metaObject->getInt64((int32_t)0xdb8c29f4U)];
    [instance setVideo:metaObject->getObject((int32_t)0x2182fe3cU)];
    [instance setPresentation:metaObject->getObject((int32_t)0xeeabfbf9U)];
    [instance setPaid_stars_total:metaObject->getInt64((int32_t)0x4750ad60U)];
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
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.active_date;
        values->insert(std::make_pair((int32_t)0x34490c3cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.source;
        values->insert(std::make_pair((int32_t)0xfa8e474aU, slot));
    }
    if ((self.flags >> 7) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.volume;
        values->insert(std::make_pair((int32_t)0x1caf8071U, slot));
    }
    if ((self.flags >> 11) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.about;
        values->insert(std::make_pair((int32_t)0xdf4f0b19U, slot));
    }
    if ((self.flags >> 13) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.raise_hand_rating;
        values->insert(std::make_pair((int32_t)0xdb8c29f4U, slot));
    }
    if ((self.flags >> 6) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.video;
        values->insert(std::make_pair((int32_t)0x2182fe3cU, slot));
    }
    if ((self.flags >> 14) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.presentation;
        values->insert(std::make_pair((int32_t)0xeeabfbf9U, slot));
    }
    if ((self.flags >> 16) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.paid_stars_total;
        values->insert(std::make_pair((int32_t)0x4750ad60U, slot));
    }
}

@end
