#import "TLRPCaccount_getWallPapers.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLaccount_WallPapers.h"

@implementation TLRPCaccount_getWallPapers

- (int)layerVersion
{
    return 228;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLaccount_WallPapers class];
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

@implementation TLRPCaccount_getWallPapers$account_getWallPapers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7967d36U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc4047dc6U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCaccount_getWallPapers$account_getWallPapers *instance = [[TLRPCaccount_getWallPapers$account_getWallPapers alloc] init];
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
