#import "TLRPCmessages_getDhConfig.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLmessages_DhConfig.h"

@implementation TLRPCmessages_getDhConfig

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
    return [TLmessages_DhConfig class];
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

@implementation TLRPCmessages_getDhConfig$messages_getDhConfig

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x26cf8950U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1a66479bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_getDhConfig$messages_getDhConfig *instance = [[TLRPCmessages_getDhConfig$messages_getDhConfig alloc] init];
    [instance setVersion:metaObject->getInt32((int32_t)0x4ea810e9U)];
    [instance setRandom_length:metaObject->getInt32((int32_t)0x5b2b3b4bU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.version;
        values->insert(std::make_pair((int32_t)0x4ea810e9U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.random_length;
        values->insert(std::make_pair((int32_t)0x5b2b3b4bU, slot));
    }
}

@end
