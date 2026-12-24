#import "TLEncryptedMessage.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLEncryptedFile.h"

@implementation TLEncryptedMessage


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

@implementation TLEncryptedMessage$encryptedMessage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xed18c118U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc086c3a7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLEncryptedMessage$encryptedMessage *instance = [[TLEncryptedMessage$encryptedMessage alloc] init];
    [instance setRandom_id:metaObject->getInt64((int32_t)0xca5a160aU)];
    [instance setChat_id:metaObject->getInt32((int32_t)0x7234457cU)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setBytes:metaObject->getBytes((int32_t)0xec5ef20aU)];
    [instance setFile:metaObject->getObject((int32_t)0x3187ec9U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.random_id;
        values->insert(std::make_pair((int32_t)0xca5a160aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.chat_id;
        values->insert(std::make_pair((int32_t)0x7234457cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.bytes;
        values->insert(std::make_pair((int32_t)0xec5ef20aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.file;
        values->insert(std::make_pair((int32_t)0x3187ec9U, slot));
    }
}

@end

@implementation TLEncryptedMessage$encryptedMessageService

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x23734b06U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x73580e6fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLEncryptedMessage$encryptedMessageService *instance = [[TLEncryptedMessage$encryptedMessageService alloc] init];
    [instance setRandom_id:metaObject->getInt64((int32_t)0xca5a160aU)];
    [instance setChat_id:metaObject->getInt32((int32_t)0x7234457cU)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setBytes:metaObject->getBytes((int32_t)0xec5ef20aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.random_id;
        values->insert(std::make_pair((int32_t)0xca5a160aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.chat_id;
        values->insert(std::make_pair((int32_t)0x7234457cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.bytes;
        values->insert(std::make_pair((int32_t)0xec5ef20aU, slot));
    }
}

@end
