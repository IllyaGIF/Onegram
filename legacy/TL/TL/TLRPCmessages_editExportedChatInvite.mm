#import "TLRPCmessages_editExportedChatInvite.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLmessages_ExportedChatInvite.h"

@implementation TLRPCmessages_editExportedChatInvite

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
    return [TLmessages_ExportedChatInvite class];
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

@implementation TLRPCmessages_editExportedChatInvite$messages_editExportedChatInvite

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xbdca2f75U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xafe572f9U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_editExportedChatInvite$messages_editExportedChatInvite *instance = [[TLRPCmessages_editExportedChatInvite$messages_editExportedChatInvite alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setLink:metaObject->getString((int32_t)0xc58224f9U)];
    [instance setExpire_date:metaObject->getInt32((int32_t)0x65ecd48aU)];
    [instance setUsage_limit:metaObject->getInt32((int32_t)0x2e51f385U)];
    [instance setRequest_needed:metaObject->getBool((int32_t)0x1ef676beU)];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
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
        slot.nativeObject = self.link;
        values->insert(std::make_pair((int32_t)0xc58224f9U, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.expire_date;
        values->insert(std::make_pair((int32_t)0x65ecd48aU, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.usage_limit;
        values->insert(std::make_pair((int32_t)0x2e51f385U, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.request_needed;
        values->insert(std::make_pair((int32_t)0x1ef676beU, slot));
    }
    if ((self.flags >> 4) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
}

@end
