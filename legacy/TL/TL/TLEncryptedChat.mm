#import "TLEncryptedChat.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLEncryptedChat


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

@implementation TLEncryptedChat$encryptedChatEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xab7ec0a0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd0f49303U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLEncryptedChat$encryptedChatEmpty *instance = [[TLEncryptedChat$encryptedChatEmpty alloc] init];
    [instance setN_id:metaObject->getInt32((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end

@implementation TLEncryptedChat$encryptedChatWaiting

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3bf703dcU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1602df74U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLEncryptedChat$encryptedChatWaiting *instance = [[TLEncryptedChat$encryptedChatWaiting alloc] init];
    [instance setN_id:metaObject->getInt32((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setAdmin_id:metaObject->getInt64((int32_t)0xdf3d1ee7U)];
    [instance setParticipant_id:metaObject->getInt64((int32_t)0x9abadf01U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.admin_id;
        values->insert(std::make_pair((int32_t)0xdf3d1ee7U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.participant_id;
        values->insert(std::make_pair((int32_t)0x9abadf01U, slot));
    }
}

@end

@implementation TLEncryptedChat$encryptedChatDiscarded

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x13d6dd27U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe2266ec5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLEncryptedChat$encryptedChatDiscarded *instance = [[TLEncryptedChat$encryptedChatDiscarded alloc] init];
    [instance setN_id:metaObject->getInt32((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end

@implementation TLEncryptedChat$encryptedChatRequested

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc878527eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x49581c53U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLEncryptedChat$encryptedChatRequested *instance = [[TLEncryptedChat$encryptedChatRequested alloc] init];
    [instance setN_id:metaObject->getInt32((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setAdmin_id:metaObject->getInt64((int32_t)0xdf3d1ee7U)];
    [instance setParticipant_id:metaObject->getInt64((int32_t)0x9abadf01U)];
    [instance setG_a:metaObject->getBytes((int32_t)0xa6887fe5U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.admin_id;
        values->insert(std::make_pair((int32_t)0xdf3d1ee7U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.participant_id;
        values->insert(std::make_pair((int32_t)0x9abadf01U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.g_a;
        values->insert(std::make_pair((int32_t)0xa6887fe5U, slot));
    }
}

@end

@implementation TLEncryptedChat$encryptedChat

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xfa56ce36U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd6d39e97U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLEncryptedChat$encryptedChat *instance = [[TLEncryptedChat$encryptedChat alloc] init];
    [instance setN_id:metaObject->getInt32((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setAdmin_id:metaObject->getInt64((int32_t)0xdf3d1ee7U)];
    [instance setParticipant_id:metaObject->getInt64((int32_t)0x9abadf01U)];
    [instance setG_a_or_b:metaObject->getBytes((int32_t)0x817dfd4aU)];
    [instance setKey_fingerprint:metaObject->getInt64((int32_t)0x3633de43U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.admin_id;
        values->insert(std::make_pair((int32_t)0xdf3d1ee7U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.participant_id;
        values->insert(std::make_pair((int32_t)0x9abadf01U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.g_a_or_b;
        values->insert(std::make_pair((int32_t)0x817dfd4aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.key_fingerprint;
        values->insert(std::make_pair((int32_t)0x3633de43U, slot));
    }
}

@end
