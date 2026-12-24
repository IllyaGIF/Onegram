#import "TLRPCaccount_getPassword.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLaccount_Password.h"

@implementation TLRPCaccount_getPassword

- (int)layerVersion
{
    return 27;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLaccount_Password class];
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

@implementation TLRPCaccount_getPassword$account_getPassword

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x548a30f5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x99c11e22U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPCaccount_getPassword$account_getPassword *instance = [[TLRPCaccount_getPassword$account_getPassword alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
