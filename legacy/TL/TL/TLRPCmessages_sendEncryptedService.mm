#import "TLRPCmessages_sendEncryptedService.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputEncryptedChat.h"
#import "TLmessages_SentEncryptedMessage.h"

@implementation TLRPCmessages_sendEncryptedService

- (int)layerVersion
{
    return 8;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLmessages_SentEncryptedMessage class];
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

@implementation TLRPCmessages_sendEncryptedService$messages_sendEncryptedService

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x32d439a4U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x748f99f5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_sendEncryptedService$messages_sendEncryptedService *instance = [[TLRPCmessages_sendEncryptedService$messages_sendEncryptedService alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setRandom_id:metaObject->getInt64((int32_t)0xca5a160aU)];
    [instance setData:metaObject->getBytes((int32_t)0xa361765dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.peer;
        values->insert(std::make_pair((int32_t)0x9344c37dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.random_id;
        values->insert(std::make_pair((int32_t)0xca5a160aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.data;
        values->insert(std::make_pair((int32_t)0xa361765dU, slot));
    }
}

@end
