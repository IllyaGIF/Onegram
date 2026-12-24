#import "TLRPCaccount_confirmPhone.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCaccount_confirmPhone

- (int)layerVersion
{
    return 54;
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

@implementation TLRPCaccount_confirmPhone$account_confirmPhone

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5f2178c3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x38b298c5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCaccount_confirmPhone$account_confirmPhone *instance = [[TLRPCaccount_confirmPhone$account_confirmPhone alloc] init];
    [instance setPhone_code_hash:metaObject->getString((int32_t)0xd4dfef1bU)];
    [instance setPhone_code:metaObject->getString((int32_t)0xbbf1e711U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.phone_code_hash;
        values->insert(std::make_pair((int32_t)0xd4dfef1bU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.phone_code;
        values->insert(std::make_pair((int32_t)0xbbf1e711U, slot));
    }
}

@end
