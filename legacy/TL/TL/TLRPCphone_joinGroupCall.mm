#import "TLRPCphone_joinGroupCall.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLDataJSON.h"
#import "TLInputGroupCall.h"
#import "TLInputPeer.h"
#import "TLUpdates.h"

@implementation TLRPCphone_joinGroupCall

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

@implementation TLRPCphone_joinGroupCall$phone_joinGroupCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8fb53057U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7749da89U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_joinGroupCall$phone_joinGroupCall *instance = [[TLRPCphone_joinGroupCall$phone_joinGroupCall alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
    [instance setJoin_as:metaObject->getObject((int32_t)0x2429d41cU)];
    [instance setInvite_hash:metaObject->getString((int32_t)0xba406a70U)];
    [instance setPublic_key:metaObject->getObject((int32_t)0x2f97cb8aU)];
    [instance setBlock:metaObject->getBytes((int32_t)0xd77bd236U)];
    [instance setParams:metaObject->getObject((int32_t)0xb58ba8a1U)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.join_as;
        values->insert(std::make_pair((int32_t)0x2429d41cU, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.invite_hash;
        values->insert(std::make_pair((int32_t)0xba406a70U, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.public_key;
        values->insert(std::make_pair((int32_t)0x2f97cb8aU, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.block;
        values->insert(std::make_pair((int32_t)0xd77bd236U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.params;
        values->insert(std::make_pair((int32_t)0xb58ba8a1U, slot));
    }
}

@end
