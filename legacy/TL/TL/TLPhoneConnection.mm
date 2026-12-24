#import "TLPhoneConnection.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLPhoneConnection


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

@implementation TLPhoneConnection$phoneConnectionNotReady

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x26bc3c3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5123f80cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLPhoneConnection$phoneConnectionNotReady *instance = [[TLPhoneConnection$phoneConnectionNotReady alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLPhoneConnection$phoneConnection


- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9d4c17c0;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x957070a3;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPhoneConnection$phoneConnection *object = [[TLPhoneConnection$phoneConnection alloc] init];
    object.flags = metaObject->getInt32((int32_t)0x81915c23);
    object.n_id = metaObject->getInt64((int32_t)0x7a5601fb);
    object.ip = metaObject->getString((int32_t)0xe5956ecc);
    object.ipv6 = metaObject->getString((int32_t)0x555f25db);
    object.port = metaObject->getInt32((int32_t)0x81ce65c9);
    object.peer_tag = metaObject->getBytes((int32_t)0x49f791e4);
    return object;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypePrimitiveInt64;
        value.primitive.int64Value = self.n_id;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0x7a5601fb, value));
    }
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypeString;
        value.nativeObject = self.ip;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0xe5956ecc, value));
    }
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypeString;
        value.nativeObject = self.ipv6;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0x555f25db, value));
    }
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypePrimitiveInt32;
        value.primitive.int32Value = self.port;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0x81ce65c9, value));
    }
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypeBytes;
        value.nativeObject = self.peer_tag;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0x49f791e4, value));
    }
}


@end

@implementation TLPhoneConnection$phoneConnectionWebrtc

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x635fe375U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x635fe375U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPhoneConnection$phoneConnectionWebrtc *instance = [[TLPhoneConnection$phoneConnectionWebrtc alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setIp:metaObject->getString((int32_t)0xe5956eccU)];
    [instance setIpv6:metaObject->getString((int32_t)0x555f25dbU)];
    [instance setPort:metaObject->getInt32((int32_t)0x81ce65c9U)];
    [instance setUsername:metaObject->getString((int32_t)0xd814e8bU)];
    [instance setPassword:metaObject->getString((int32_t)0x8e49a0e8U)];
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
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.ip;
        values->insert(std::make_pair((int32_t)0xe5956eccU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.ipv6;
        values->insert(std::make_pair((int32_t)0x555f25dbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.port;
        values->insert(std::make_pair((int32_t)0x81ce65c9U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.username;
        values->insert(std::make_pair((int32_t)0xd814e8bU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.password;
        values->insert(std::make_pair((int32_t)0x8e49a0e8U, slot));
    }
}

@end
