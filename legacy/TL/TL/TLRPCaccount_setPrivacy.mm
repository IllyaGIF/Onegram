#import "TLRPCaccount_setPrivacy.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPrivacyKey.h"
#import "TLaccount_PrivacyRules.h"

@implementation TLRPCaccount_setPrivacy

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

@implementation TLRPCaccount_setPrivacy$account_setPrivacy

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc9f81ce8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9d958687U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCaccount_setPrivacy$account_setPrivacy *instance = [[TLRPCaccount_setPrivacy$account_setPrivacy alloc] init];
    [instance setKey:metaObject->getObject((int32_t)0x6d6f838dU)];
    [instance setRules:metaObject->getArray((int32_t)0x2aa6ccaU)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.rules;
        values->insert(std::make_pair((int32_t)0x2aa6ccaU, slot));
    }
}

@end
