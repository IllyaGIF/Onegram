#import "TLRPCaccount_getAccountTTL.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLAccountDaysTTL.h"

@implementation TLRPCaccount_getAccountTTL

- (int)layerVersion
{
    return 19;
}

- (int)impliedResponseSignature
{
    return (int)0xb8d0afdfU;
}

- (Class)responseClass
{
    return [TLAccountDaysTTL class];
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

@implementation TLRPCaccount_getAccountTTL$account_getAccountTTL

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8fc711dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x595d640dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPCaccount_getAccountTTL$account_getAccountTTL *instance = [[TLRPCaccount_getAccountTTL$account_getAccountTTL alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
