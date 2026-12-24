#import "TLRPCaccount_changePhone.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLUser.h"

@implementation TLRPCaccount_changePhone

- (int)layerVersion
{
    return 20;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLUser class];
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

@implementation TLRPCaccount_changePhone$account_changePhone

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x70c32edbU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xdd2757c6U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCaccount_changePhone$account_changePhone *instance = [[TLRPCaccount_changePhone$account_changePhone alloc] init];
    [instance setPhone_number:metaObject->getString((int32_t)0xaecb6c79U)];
    [instance setPhone_code_hash:metaObject->getString((int32_t)0xd4dfef1bU)];
    [instance setPhone_code:metaObject->getString((int32_t)0xbbf1e711U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.phone_number;
        values->insert(std::make_pair((int32_t)0xaecb6c79U, slot));
    }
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
