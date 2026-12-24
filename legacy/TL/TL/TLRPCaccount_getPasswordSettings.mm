#import "TLRPCaccount_getPasswordSettings.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputCheckPasswordSRP.h"
#import "TLaccount_PasswordSettings.h"

@implementation TLRPCaccount_getPasswordSettings

- (int)layerVersion
{
    return 27;
}

- (int)impliedResponseSignature
{
    return (int)0x9cd4eaf9U;
}

- (Class)responseClass
{
    return [TLaccount_PasswordSettings class];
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

@implementation TLRPCaccount_getPasswordSettings$account_getPasswordSettings

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9cd4eaf9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x63e203c3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCaccount_getPasswordSettings$account_getPasswordSettings *instance = [[TLRPCaccount_getPasswordSettings$account_getPasswordSettings alloc] init];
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
