#import "TLmessages_SentEncryptedMessage.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLEncryptedFile.h"

@implementation TLmessages_SentEncryptedMessage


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

@implementation TLmessages_SentEncryptedMessage$messages_sentEncryptedMessage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x560f8935U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3870329cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_SentEncryptedMessage$messages_sentEncryptedMessage *instance = [[TLmessages_SentEncryptedMessage$messages_sentEncryptedMessage alloc] init];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
}

@end

@implementation TLmessages_SentEncryptedMessage$messages_sentEncryptedFile

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9493ff32U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb2f767d7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_SentEncryptedMessage$messages_sentEncryptedFile *instance = [[TLmessages_SentEncryptedMessage$messages_sentEncryptedFile alloc] init];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setFile:metaObject->getObject((int32_t)0x3187ec9U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.file;
        values->insert(std::make_pair((int32_t)0x3187ec9U, slot));
    }
}

@end
