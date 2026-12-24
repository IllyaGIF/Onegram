#import "TLRPCpremium_getBoostsList.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLpremium_BoostsList.h"

@implementation TLRPCpremium_getBoostsList

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return (int)0x86f8613cU;
}

- (Class)responseClass
{
    return [TLpremium_BoostsList class];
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

@implementation TLRPCpremium_getBoostsList$premium_getBoostsList

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x60f67660U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3892c1abU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCpremium_getBoostsList$premium_getBoostsList *instance = [[TLRPCpremium_getBoostsList$premium_getBoostsList alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setOffset:metaObject->getString((int32_t)0xfc56269U)];
    [instance setLimit:metaObject->getInt32((int32_t)0xb8433fcaU)];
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
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.peer;
        values->insert(std::make_pair((int32_t)0x9344c37dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.limit;
        values->insert(std::make_pair((int32_t)0xb8433fcaU, slot));
    }
}

@end
