#import "TLRPCauth_requestPasswordRecovery.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLauth_PasswordRecovery.h"

@implementation TLRPCauth_requestPasswordRecovery

- (int)layerVersion
{
    return 27;
}

- (int)impliedResponseSignature
{
    return (int)0x137948a5U;
}

- (Class)responseClass
{
    return [TLauth_PasswordRecovery class];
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

@implementation TLRPCauth_requestPasswordRecovery$auth_requestPasswordRecovery

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd897bc66U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc44309feU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPCauth_requestPasswordRecovery$auth_requestPasswordRecovery *instance = [[TLRPCauth_requestPasswordRecovery$auth_requestPasswordRecovery alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
