#import "TLRPCauth_cancelCode.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCauth_cancelCode

- (int)layerVersion
{
    return 50;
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

@implementation TLRPCauth_cancelCode$auth_cancelCode

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1f040578U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2f5b84ffU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCauth_cancelCode$auth_cancelCode *instance = [[TLRPCauth_cancelCode$auth_cancelCode alloc] init];
    [instance setPhone_number:metaObject->getString((int32_t)0xaecb6c79U)];
    [instance setPhone_code_hash:metaObject->getString((int32_t)0xd4dfef1bU)];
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
}

@end
