#import "TLRPCaccount_resetAuthorization.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCaccount_resetAuthorization

- (int)layerVersion
{
    return 26;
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

@implementation TLRPCaccount_resetAuthorization$account_resetAuthorization

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xdf77f3bcU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xea144ef4U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCaccount_resetAuthorization$account_resetAuthorization *instance = [[TLRPCaccount_resetAuthorization$account_resetAuthorization alloc] init];
    [instance setN_hash:metaObject->getInt64((int32_t)0xc152e470U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_hash;
        values->insert(std::make_pair((int32_t)0xc152e470U, slot));
    }
}

@end
