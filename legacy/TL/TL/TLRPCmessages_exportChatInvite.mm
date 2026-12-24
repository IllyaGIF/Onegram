#import "TLRPCmessages_exportChatInvite.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLExportedChatInvite.h"
#import "TLInputPeer.h"

@implementation TLRPCmessages_exportChatInvite

- (int)layerVersion
{
    return 228;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLExportedChatInvite class];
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

@implementation TLRPCmessages_exportChatInvite$messages_exportChatInvite

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa455de90U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3fe1647cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_exportChatInvite$messages_exportChatInvite *instance = [[TLRPCmessages_exportChatInvite$messages_exportChatInvite alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setExpire_date:metaObject->getInt32((int32_t)0x65ecd48aU)];
    [instance setUsage_limit:metaObject->getInt32((int32_t)0x2e51f385U)];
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
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.peer;
        values->insert(std::make_pair((int32_t)0x9344c37dU, slot));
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
    if ((self.flags >> 4) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
    if ((self.flags >> 5) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.subscription_pricing;
        values->insert(std::make_pair((int32_t)0xc16e75b1U, slot));
    }
}

@end
