#import "TLPrivacyKey.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLPrivacyKey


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

@implementation TLPrivacyKey$privacyKeyStatusTimestamp

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xbc2eab30U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x44f2ddc3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLPrivacyKey$privacyKeyStatusTimestamp *instance = [[TLPrivacyKey$privacyKeyStatusTimestamp alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLPrivacyKey$privacyKeyChatInvite

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x500e6dfaU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x481adf95U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLPrivacyKey$privacyKeyChatInvite *instance = [[TLPrivacyKey$privacyKeyChatInvite alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLPrivacyKey$privacyKeyPhoneCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3d662b7bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xda7dacf7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLPrivacyKey$privacyKeyPhoneCall *instance = [[TLPrivacyKey$privacyKeyPhoneCall alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
