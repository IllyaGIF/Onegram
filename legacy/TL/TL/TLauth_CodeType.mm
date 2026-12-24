#import "TLauth_CodeType.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLauth_CodeType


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

@implementation TLauth_CodeType$auth_codeTypeSms

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x72a3158cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa372a139U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLauth_CodeType$auth_codeTypeSms *instance = [[TLauth_CodeType$auth_codeTypeSms alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLauth_CodeType$auth_codeTypeCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x741cd3e3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x93c0e85fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLauth_CodeType$auth_codeTypeCall *instance = [[TLauth_CodeType$auth_codeTypeCall alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLauth_CodeType$auth_codeTypeFlashCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x226ccefbU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x702954acU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLauth_CodeType$auth_codeTypeFlashCall *instance = [[TLauth_CodeType$auth_codeTypeFlashCall alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
