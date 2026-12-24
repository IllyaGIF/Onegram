#import "TLRPCmessages_requestEncryption.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLEncryptedChat.h"
#import "TLInputUser.h"

@implementation TLRPCmessages_requestEncryption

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
    return [TLEncryptedChat class];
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

@implementation TLRPCmessages_requestEncryption$messages_requestEncryption

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf64daf43U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x99df1c99U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_requestEncryption$messages_requestEncryption *instance = [[TLRPCmessages_requestEncryption$messages_requestEncryption alloc] init];
    [instance setUser_id:metaObject->getObject((int32_t)0xafdf4073U)];
    [instance setRandom_id:metaObject->getInt32((int32_t)0xca5a160aU)];
    [instance setG_a:metaObject->getBytes((int32_t)0xa6887fe5U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.random_id;
        values->insert(std::make_pair((int32_t)0xca5a160aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.g_a;
        values->insert(std::make_pair((int32_t)0xa6887fe5U, slot));
    }
}

@end
