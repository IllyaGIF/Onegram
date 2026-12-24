#import "TLExportedChatInvite.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLExportedChatInvite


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

@implementation TLExportedChatInvite$chatInviteEmpty : TLExportedChatInvite


- (int32_t)TLconstructorSignature
{
    return (int32_t)0x69df3769;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7d4b68cc;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLExportedChatInvite$chatInviteEmpty *object = [[TLExportedChatInvite$chatInviteEmpty alloc] init];
    return object;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}


@end

@implementation TLExportedChatInvite$chatInviteExported

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa22cbd96U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x66a0ceadU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLExportedChatInvite$chatInviteExported *instance = [[TLExportedChatInvite$chatInviteExported alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setLink:metaObject->getString((int32_t)0xc58224f9U)];
    [instance setAdmin_id:metaObject->getInt64((int32_t)0xdf3d1ee7U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setStart_date:metaObject->getInt32((int32_t)0x1c46df41U)];
    [instance setExpire_date:metaObject->getInt32((int32_t)0x65ecd48aU)];
    [instance setUsage_limit:metaObject->getInt32((int32_t)0x2e51f385U)];
    [instance setUsage:metaObject->getInt32((int32_t)0x5b424643U)];
    [instance setRequested:metaObject->getInt32((int32_t)0xd498b81bU)];
    [instance setSubscription_expired:metaObject->getInt32((int32_t)0x90aa6b44U)];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
    [instance setSubscription_pricing:metaObject->getObject((int32_t)0xc16e75b1U)];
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
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.link;
        values->insert(std::make_pair((int32_t)0xc58224f9U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.admin_id;
        values->insert(std::make_pair((int32_t)0xdf3d1ee7U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    if ((self.flags >> 4) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.start_date;
        values->insert(std::make_pair((int32_t)0x1c46df41U, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.expire_date;
        values->insert(std::make_pair((int32_t)0x65ecd48aU, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.usage_limit;
        values->insert(std::make_pair((int32_t)0x2e51f385U, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.usage;
        values->insert(std::make_pair((int32_t)0x5b424643U, slot));
    }
    if ((self.flags >> 7) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.requested;
        values->insert(std::make_pair((int32_t)0xd498b81bU, slot));
    }
    if ((self.flags >> 10) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.subscription_expired;
        values->insert(std::make_pair((int32_t)0x90aa6b44U, slot));
    }
    if ((self.flags >> 8) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
    if ((self.flags >> 9) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.subscription_pricing;
        values->insert(std::make_pair((int32_t)0xc16e75b1U, slot));
    }
}

@end

@implementation TLExportedChatInvite$chatInvitePublicJoinRequests

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xed107ab7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x29a6068bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLExportedChatInvite$chatInvitePublicJoinRequests *instance = [[TLExportedChatInvite$chatInvitePublicJoinRequests alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
