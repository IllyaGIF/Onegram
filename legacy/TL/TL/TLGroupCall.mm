#import "TLGroupCall.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLPeer.h"

#import "TLUpdates.h"

@implementation TLRPCphone_sendGroupCallMessage
- (int)layerVersion { return 233; }
- (int)impliedResponseSignature { return 0; }
- (Class)responseClass { return [TLUpdates class]; }
- (int32_t)TLconstructorSignature { return (int32_t)0xb1d11410U; }
- (int32_t)TLconstructorName { return -1; }
- (void)TLserialize:(NSOutputStream *)os
{
    [os writeInt32:0];
    [os writeInt32:(int32_t)0xd8aa840fU];
    [os writeInt64:self.callId];
    [os writeInt64:self.accessHash];
    [os writeInt64:self.randomId];
    [os writeInt32:0x751f3146];
    [os writeString:self.text];
    [os writeInt32:0x1cb5c415];
    [os writeInt32:0];
}
@end

@implementation TLGroupCall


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

@implementation TLGroupCall$groupCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xefb2b617U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x53d64a86U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLGroupCall$groupCall *instance = [[TLGroupCall$groupCall alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    [instance setParticipants_count:metaObject->getInt32((int32_t)0xeb6aa445U)];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
    [instance setStream_dc_id:metaObject->getInt32((int32_t)0x16cb9138U)];
    [instance setRecord_start_date:metaObject->getInt32((int32_t)0xcaa29cdcU)];
    [instance setSchedule_date:metaObject->getInt32((int32_t)0x542b3e4bU)];
    [instance setUnmuted_video_count:metaObject->getInt32((int32_t)0xb502c3e5U)];
    [instance setUnmuted_video_limit:metaObject->getInt32((int32_t)0xd3305985U)];
    [instance setVersion:metaObject->getInt32((int32_t)0x4ea810e9U)];
    [instance setInvite_link:metaObject->getString((int32_t)0xfd46d20aU)];
    [instance setSend_paid_messages_stars:metaObject->getInt64((int32_t)0xf85263deU)];
    [instance setDefault_send_as:metaObject->getObject((int32_t)0xe3a88ca1U)];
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
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.participants_count;
        values->insert(std::make_pair((int32_t)0xeb6aa445U, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
    if ((self.flags >> 4) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.stream_dc_id;
        values->insert(std::make_pair((int32_t)0x16cb9138U, slot));
    }
    if ((self.flags >> 5) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.record_start_date;
        values->insert(std::make_pair((int32_t)0xcaa29cdcU, slot));
    }
    if ((self.flags >> 7) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.schedule_date;
        values->insert(std::make_pair((int32_t)0x542b3e4bU, slot));
    }
    if ((self.flags >> 10) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.unmuted_video_count;
        values->insert(std::make_pair((int32_t)0xb502c3e5U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.unmuted_video_limit;
        values->insert(std::make_pair((int32_t)0xd3305985U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.version;
        values->insert(std::make_pair((int32_t)0x4ea810e9U, slot));
    }
    if ((self.flags >> 16) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.invite_link;
        values->insert(std::make_pair((int32_t)0xfd46d20aU, slot));
    }
    if ((self.flags >> 20) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.send_paid_messages_stars;
        values->insert(std::make_pair((int32_t)0xf85263deU, slot));
    }
    if ((self.flags >> 21) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.default_send_as;
        values->insert(std::make_pair((int32_t)0xe3a88ca1U, slot));
    }
}

@end

@implementation TLGroupCall$groupCallDiscarded

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7780bcb4U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3fb67d10U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLGroupCall$groupCallDiscarded *instance = [[TLGroupCall$groupCallDiscarded alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    [instance setDuration:metaObject->getInt32((int32_t)0xac00f752U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.duration;
        values->insert(std::make_pair((int32_t)0xac00f752U, slot));
    }
}

@end
