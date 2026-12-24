#import "TLRPCauth_checkPassword.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputCheckPasswordSRP.h"
#import "TLauth_Authorization.h"

@implementation TLRPCauth_checkPassword

- (int)layerVersion
{
    return 27;
}

- (int)impliedResponseSignature
{
    return (int)0xb1937d19U;
}

- (Class)responseClass
{
    return [TLauth_Authorization class];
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

@implementation TLRPCauth_checkPassword$auth_checkPassword

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd18b4d16U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xdb1254c3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCauth_checkPassword$auth_checkPassword *instance = [[TLRPCauth_checkPassword$auth_checkPassword alloc] init];
    [instance setPassword:metaObject->getObject((int32_t)0x5aa034f2U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.password;
        values->insert(std::make_pair((int32_t)0x5aa034f2U, slot));
    }
}

@end
