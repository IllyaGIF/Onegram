#import "TLChannelParticipant.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLChannelAdminRights.h"
#import "TLChannelBannedRights.h"

@implementation TLChannelParticipant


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

@implementation TLChannelParticipant$channelParticipant

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x15ebac1dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x62bdefabU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelParticipant$channelParticipant *instance = [[TLChannelParticipant$channelParticipant alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
}

@end

@implementation TLChannelParticipant$channelParticipantSelf

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa3289a6dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1f33494dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelParticipant$channelParticipantSelf *instance = [[TLChannelParticipant$channelParticipantSelf alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setInviter_id:metaObject->getInt64((int32_t)0x9ddfbd93U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.inviter_id;
        values->insert(std::make_pair((int32_t)0x9ddfbd93U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
}

@end

@implementation TLChannelParticipant$channelParticipantCreator

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe3e2e1f9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x32ce00ffU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelParticipant$channelParticipantCreator *instance = [[TLChannelParticipant$channelParticipantCreator alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
}

@end

@implementation TLChannelParticipant$channelParticipantAdmin

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa82fa898U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd92d146cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelParticipant$channelParticipantAdmin *instance = [[TLChannelParticipant$channelParticipantAdmin alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setInviter_id:metaObject->getInt64((int32_t)0x9ddfbd93U)];
    [instance setPromoted_by:metaObject->getInt64((int32_t)0x525bb9d2U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setAdmin_rights:metaObject->getObject((int32_t)0x86c3114fU)];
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
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.inviter_id;
        values->insert(std::make_pair((int32_t)0x9ddfbd93U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.promoted_by;
        values->insert(std::make_pair((int32_t)0x525bb9d2U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.admin_rights;
        values->insert(std::make_pair((int32_t)0x86c3114fU, slot));
    }
}

@end

@implementation TLChannelParticipant$channelParticipantBanned

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x222c1886U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xee8ea686U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelParticipant$channelParticipantBanned *instance = [[TLChannelParticipant$channelParticipantBanned alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setKicked_by:metaObject->getInt64((int32_t)0xd6716483U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setBanned_rights:metaObject->getObject((int32_t)0x7ecb6900U)];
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
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.kicked_by;
        values->insert(std::make_pair((int32_t)0xd6716483U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.banned_rights;
        values->insert(std::make_pair((int32_t)0x7ecb6900U, slot));
    }
}

@end

