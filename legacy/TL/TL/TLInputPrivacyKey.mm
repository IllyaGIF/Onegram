#import "TLInputPrivacyKey.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLInputPrivacyKey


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

@implementation TLInputPrivacyKey$inputPrivacyKeyStatusTimestamp

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4f96cb18U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x364e966fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputPrivacyKey$inputPrivacyKeyStatusTimestamp *instance = [[TLInputPrivacyKey$inputPrivacyKeyStatusTimestamp alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLInputPrivacyKey$inputPrivacyKeyChatInvite

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xbdfb0426U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x60d4dc4bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputPrivacyKey$inputPrivacyKeyChatInvite *instance = [[TLInputPrivacyKey$inputPrivacyKeyChatInvite alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLInputPrivacyKey$inputPrivacyKeyPhoneCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xfabadc5fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x6c3f60ceU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputPrivacyKey$inputPrivacyKeyPhoneCall *instance = [[TLInputPrivacyKey$inputPrivacyKeyPhoneCall alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
