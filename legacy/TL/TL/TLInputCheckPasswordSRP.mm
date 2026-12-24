#import "TLInputCheckPasswordSRP.h"

@implementation TLInputCheckPasswordSRP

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

@implementation TLInputCheckPasswordSRP$inputCheckPasswordSRP

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd27ff082U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4d9e32d1U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputCheckPasswordSRP$inputCheckPasswordSRP *instance = [[TLInputCheckPasswordSRP$inputCheckPasswordSRP alloc] init];
    [instance setSrp_id:metaObject->getInt64((int32_t)0x0b686027U)];
    [instance setA:metaObject->getBytes((int32_t)0x217b21f3U)];
    [instance setM1:metaObject->getBytes((int32_t)0x3fe0a3baU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.srp_id;
        values->insert(std::make_pair((int32_t)0x0b686027U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.A;
        values->insert(std::make_pair((int32_t)0x217b21f3U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.M1;
        values->insert(std::make_pair((int32_t)0x3fe0a3baU, slot));
    }
}

@end

@implementation TLInputCheckPasswordSRP$inputCheckPasswordEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9880f658U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x80cec44aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputCheckPasswordSRP$inputCheckPasswordEmpty *instance = [[TLInputCheckPasswordSRP$inputCheckPasswordEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
