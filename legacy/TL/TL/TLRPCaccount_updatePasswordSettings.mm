#import "TLRPCaccount_updatePasswordSettings.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputCheckPasswordSRP.h"
#import "TLaccount_PasswordInputSettings.h"

@implementation TLRPCaccount_updatePasswordSettings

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

@implementation TLRPCaccount_updatePasswordSettings$account_updatePasswordSettings

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa59b102fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x6dd689a2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCaccount_updatePasswordSettings$account_updatePasswordSettings *instance = [[TLRPCaccount_updatePasswordSettings$account_updatePasswordSettings alloc] init];
    [instance setPassword:metaObject->getObject((int32_t)0x5aa034f2U)];
    [instance setN_new_settings:metaObject->getObject((int32_t)0xbbcb0183U)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.n_new_settings;
        values->insert(std::make_pair((int32_t)0xbbcb0183U, slot));
    }
}

@end
