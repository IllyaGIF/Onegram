#import "TLRPCmessages_getChatInviteImporters.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLInputUser.h"
#import "TLmessages_ChatInviteImporters.h"

@implementation TLRPCmessages_getChatInviteImporters

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return (int)0x81b6b00aU;
}

- (Class)responseClass
{
    return [TLmessages_ChatInviteImporters class];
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

@implementation TLRPCmessages_getChatInviteImporters$messages_getChatInviteImporters

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xdf04dd4eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5e0fc3fdU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_getChatInviteImporters$messages_getChatInviteImporters *instance = [[TLRPCmessages_getChatInviteImporters$messages_getChatInviteImporters alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setLink:metaObject->getString((int32_t)0xc58224f9U)];
    [instance setQ:metaObject->getString((int32_t)0xcd45cb1cU)];
    [instance setOffset_date:metaObject->getInt32((int32_t)0xe37adfc2U)];
    [instance setOffset_user:metaObject->getObject((int32_t)0x1808ef0fU)];
    [instance setLimit:metaObject->getInt32((int32_t)0xb8433fcaU)];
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
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.link;
        values->insert(std::make_pair((int32_t)0xc58224f9U, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.q;
        values->insert(std::make_pair((int32_t)0xcd45cb1cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset_date;
        values->insert(std::make_pair((int32_t)0xe37adfc2U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.offset_user;
        values->insert(std::make_pair((int32_t)0x1808ef0fU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.limit;
        values->insert(std::make_pair((int32_t)0xb8433fcaU, slot));
    }
}

@end
