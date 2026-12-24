#import "TLauth_PasswordRecovery.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLauth_PasswordRecovery


- (int32_t)TLconstructorSignature
{
    return 0;
}

- (int32_t)TLconstructorName
{
    return 0;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}


@end

@implementation TLauth_PasswordRecovery$auth_passwordRecovery

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x137948a5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa314075dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLauth_PasswordRecovery$auth_passwordRecovery *instance = [[TLauth_PasswordRecovery$auth_passwordRecovery alloc] init];
    [instance setEmail_pattern:metaObject->getString((int32_t)0x2499ca21U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.email_pattern;
        values->insert(std::make_pair((int32_t)0x2499ca21U, slot));
    }
}

@end
