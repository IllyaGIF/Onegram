#import "TLRPCphone_toggleGroupCallSettings.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputGroupCall.h"
#import "TLUpdates.h"

@implementation TLRPCphone_toggleGroupCallSettings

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

@implementation TLRPCphone_toggleGroupCallSettings$phone_toggleGroupCallSettings

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x974392f2U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2839b5c8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_toggleGroupCallSettings$phone_toggleGroupCallSettings *instance = [[TLRPCphone_toggleGroupCallSettings$phone_toggleGroupCallSettings alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
    [instance setJoin_muted:metaObject->getBool((int32_t)0x606d80U)];
    [instance setMessages_enabled:metaObject->getBool((int32_t)0xeb8f3d56U)];
    [instance setSend_paid_messages_stars:metaObject->getInt64((int32_t)0xf85263deU)];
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
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.join_muted;
        values->insert(std::make_pair((int32_t)0x606d80U, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.messages_enabled;
        values->insert(std::make_pair((int32_t)0xeb8f3d56U, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.send_paid_messages_stars;
        values->insert(std::make_pair((int32_t)0xf85263deU, slot));
    }
}

@end
