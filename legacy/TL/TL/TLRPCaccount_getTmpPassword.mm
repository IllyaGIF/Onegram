#import "TLRPCaccount_getTmpPassword.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputCheckPasswordSRP.h"
#import "TLaccount_TmpPassword.h"

@implementation TLRPCaccount_getTmpPassword

- (int)layerVersion
{
    return 64;
}

- (int)impliedResponseSignature
{
    return (int)0xdb64fd34U;
}

- (Class)responseClass
{
    return [TLaccount_TmpPassword class];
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

@implementation TLRPCaccount_getTmpPassword$account_getTmpPassword

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x449e0b51U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8b211c75U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCaccount_getTmpPassword$account_getTmpPassword *instance = [[TLRPCaccount_getTmpPassword$account_getTmpPassword alloc] init];
    [instance setPassword:metaObject->getObject((int32_t)0x5aa034f2U)];
    [instance setPeriod:metaObject->getInt32((int32_t)0xc19ffb71U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.password;
        values->insert(std::make_pair((int32_t)0x5aa034f2U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.period;
        values->insert(std::make_pair((int32_t)0xc19ffb71U, slot));
    }
}

@end
