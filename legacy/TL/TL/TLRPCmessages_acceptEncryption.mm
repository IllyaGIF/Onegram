#import "TLRPCmessages_acceptEncryption.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLEncryptedChat.h"
#import "TLInputEncryptedChat.h"

@implementation TLRPCmessages_acceptEncryption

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

@implementation TLRPCmessages_acceptEncryption$messages_acceptEncryption

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3dbc0415U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd836a254U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_acceptEncryption$messages_acceptEncryption *instance = [[TLRPCmessages_acceptEncryption$messages_acceptEncryption alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setG_b:metaObject->getBytes((int32_t)0x5643e234U)];
    [instance setKey_fingerprint:metaObject->getInt64((int32_t)0x3633de43U)];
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
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.g_b;
        values->insert(std::make_pair((int32_t)0x5643e234U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.key_fingerprint;
        values->insert(std::make_pair((int32_t)0x3633de43U, slot));
    }
}

@end
