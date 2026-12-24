#import "TLChatInviteImporter.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLChatInviteImporter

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

@implementation TLChatInviteImporter$chatInviteImporter

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8c5adfd9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3322e225U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChatInviteImporter$chatInviteImporter *instance = [[TLChatInviteImporter$chatInviteImporter alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setAbout:metaObject->getString((int32_t)0xdf4f0b19U)];
    [instance setApproved_by:metaObject->getInt64((int32_t)0x7992f039U)];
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
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.about;
        values->insert(std::make_pair((int32_t)0xdf4f0b19U, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.approved_by;
        values->insert(std::make_pair((int32_t)0x7992f039U, slot));
    }
}

@end
