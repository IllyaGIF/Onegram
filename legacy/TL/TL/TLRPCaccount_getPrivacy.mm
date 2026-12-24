#import "TLRPCaccount_getPrivacy.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPrivacyKey.h"
#import "TLaccount_PrivacyRules.h"

@implementation TLRPCaccount_getPrivacy

- (int)layerVersion
{
    return 19;
}

- (int)impliedResponseSignature
{
    return (int)0x554abb6fU;
}

- (Class)responseClass
{
    return [TLaccount_PrivacyRules class];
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

@implementation TLRPCaccount_getPrivacy$account_getPrivacy

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xdadbc950U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x47cf378fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCaccount_getPrivacy$account_getPrivacy *instance = [[TLRPCaccount_getPrivacy$account_getPrivacy alloc] init];
    [instance setKey:metaObject->getObject((int32_t)0x6d6f838dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.key;
        values->insert(std::make_pair((int32_t)0x6d6f838dU, slot));
    }
}

@end
