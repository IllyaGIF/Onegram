#import "TLRPCaccount_getAuthorizations.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLaccount_Authorizations.h"

@implementation TLRPCaccount_getAuthorizations

- (int)layerVersion
{
    return 26;
}

- (int)impliedResponseSignature
{
    return (int)0x1250abdeU;
}

- (Class)responseClass
{
    return [TLaccount_Authorizations class];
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

@implementation TLRPCaccount_getAuthorizations$account_getAuthorizations

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe320c158U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb28a0f5bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPCaccount_getAuthorizations$account_getAuthorizations *instance = [[TLRPCaccount_getAuthorizations$account_getAuthorizations alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
