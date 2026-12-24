#import "TLRPCmessages_setEncryptedTyping.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputEncryptedChat.h"

@implementation TLRPCmessages_setEncryptedTyping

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
    return [NSNumber class];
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

@implementation TLRPCmessages_setEncryptedTyping$messages_setEncryptedTyping

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x791451edU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8bb2428dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_setEncryptedTyping$messages_setEncryptedTyping *instance = [[TLRPCmessages_setEncryptedTyping$messages_setEncryptedTyping alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setTyping:metaObject->getBool((int32_t)0x77929cefU)];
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
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.typing;
        values->insert(std::make_pair((int32_t)0x77929cefU, slot));
    }
}

@end
