#import "TLInputPeer.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLInputPeer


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

@implementation TLInputPeer$inputPeerEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7f3b18eaU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa74ec2c1U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputPeer$inputPeerEmpty *instance = [[TLInputPeer$inputPeerEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLInputPeer$inputPeerSelf

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7da07ec9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd83b195aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputPeer$inputPeerSelf *instance = [[TLInputPeer$inputPeerSelf alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLInputPeer$inputPeerChat

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x35a95cb9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4697094bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputPeer$inputPeerChat *instance = [[TLInputPeer$inputPeerChat alloc] init];
    [instance setChat_id:metaObject->getInt64((int32_t)0x7234457cU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.chat_id;
        values->insert(std::make_pair((int32_t)0x7234457cU, slot));
    }
}

@end

@implementation TLInputPeer$inputPeerUser

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xdde8a54cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x29e02491U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputPeer$inputPeerUser *instance = [[TLInputPeer$inputPeerUser alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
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
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
}

@end

@implementation TLInputPeer$inputPeerChannel

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x27bcbbfcU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8fc84fa0U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputPeer$inputPeerChannel *instance = [[TLInputPeer$inputPeerChannel alloc] init];
    [instance setChannel_id:metaObject->getInt64((int32_t)0x1cfcdb86U)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.channel_id;
        values->insert(std::make_pair((int32_t)0x1cfcdb86U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
}

@end
