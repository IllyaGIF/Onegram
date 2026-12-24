#import "TLmessages_DhConfig.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLmessages_DhConfig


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

@implementation TLmessages_DhConfig$messages_dhConfigNotModified

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc0e24635U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4271272bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_DhConfig$messages_dhConfigNotModified *instance = [[TLmessages_DhConfig$messages_dhConfigNotModified alloc] init];
    [instance setRandom:metaObject->getBytes((int32_t)0x5e7f46f5U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.random;
        values->insert(std::make_pair((int32_t)0x5e7f46f5U, slot));
    }
}

@end

@implementation TLmessages_DhConfig$messages_dhConfig

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2c221eddU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x911db814U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_DhConfig$messages_dhConfig *instance = [[TLmessages_DhConfig$messages_dhConfig alloc] init];
    [instance setG:metaObject->getInt32((int32_t)0x75e1067aU)];
    [instance setP:metaObject->getBytes((int32_t)0xb91d8925U)];
    [instance setVersion:metaObject->getInt32((int32_t)0x4ea810e9U)];
    [instance setRandom:metaObject->getBytes((int32_t)0x5e7f46f5U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.g;
        values->insert(std::make_pair((int32_t)0x75e1067aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.p;
        values->insert(std::make_pair((int32_t)0xb91d8925U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.version;
        values->insert(std::make_pair((int32_t)0x4ea810e9U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.random;
        values->insert(std::make_pair((int32_t)0x5e7f46f5U, slot));
    }
}

@end
