#import "TLRPCaccount_getWebAuthorizations.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLaccount_WebAuthorizations.h"

@implementation TLRPCaccount_getWebAuthorizations

- (int)layerVersion
{
    return 76;
}

- (int)impliedResponseSignature
{
    return (int)0xed56c9fcU;
}

- (Class)responseClass
{
    return [TLaccount_WebAuthorizations class];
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

@implementation TLRPCaccount_getWebAuthorizations$account_getWebAuthorizations

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x182e6d6fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb8b49554U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPCaccount_getWebAuthorizations$account_getWebAuthorizations *instance = [[TLRPCaccount_getWebAuthorizations$account_getWebAuthorizations alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
