#import "TLPrivacyRule.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLPrivacyRule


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

@implementation TLPrivacyRule$privacyValueAllowContacts

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xfffe1bacU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xeb9d8189U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLPrivacyRule$privacyValueAllowContacts *instance = [[TLPrivacyRule$privacyValueAllowContacts alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLPrivacyRule$privacyValueAllowAll

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x65427b82U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1c4faf84U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLPrivacyRule$privacyValueAllowAll *instance = [[TLPrivacyRule$privacyValueAllowAll alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLPrivacyRule$privacyValueAllowUsers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4d5bbe0cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x11fc301cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPrivacyRule$privacyValueAllowUsers *instance = [[TLPrivacyRule$privacyValueAllowUsers alloc] init];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end

@implementation TLPrivacyRule$privacyValueDisallowContacts

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf888fa1aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xec102e9bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLPrivacyRule$privacyValueDisallowContacts *instance = [[TLPrivacyRule$privacyValueDisallowContacts alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLPrivacyRule$privacyValueDisallowAll

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8b73e763U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4219ce13U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLPrivacyRule$privacyValueDisallowAll *instance = [[TLPrivacyRule$privacyValueDisallowAll alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLPrivacyRule$privacyValueDisallowUsers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc7f49b7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9c2b188bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPrivacyRule$privacyValueDisallowUsers *instance = [[TLPrivacyRule$privacyValueDisallowUsers alloc] init];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end
