#import "TLRPCphone_getGroupParticipants.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputGroupCall.h"
#import "TLphone_GroupParticipants.h"

@implementation TLRPCphone_getGroupParticipants

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return (int)0xf47751b6U;
}

- (Class)responseClass
{
    return [TLphone_GroupParticipants class];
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

@implementation TLRPCphone_getGroupParticipants$phone_getGroupParticipants

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc558d8abU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7ce4288cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_getGroupParticipants$phone_getGroupParticipants *instance = [[TLRPCphone_getGroupParticipants$phone_getGroupParticipants alloc] init];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
    [instance setIds:metaObject->getArray((int32_t)0x3bfd4d37U)];
    [instance setSources:metaObject->getArray((int32_t)0x7392958U)];
    [instance setOffset:metaObject->getString((int32_t)0xfc56269U)];
    [instance setLimit:metaObject->getInt32((int32_t)0xb8433fcaU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.call;
        values->insert(std::make_pair((int32_t)0xd4cc3434U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.ids;
        values->insert(std::make_pair((int32_t)0x3bfd4d37U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.sources;
        values->insert(std::make_pair((int32_t)0x7392958U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.limit;
        values->insert(std::make_pair((int32_t)0xb8433fcaU, slot));
    }
}

@end
