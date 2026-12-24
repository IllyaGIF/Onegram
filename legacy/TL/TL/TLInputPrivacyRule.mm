#import "TLInputPrivacyRule.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLInputPrivacyRule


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

@implementation TLInputPrivacyRule$inputPrivacyValueAllowContacts

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd09e07bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xfc107595U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputPrivacyRule$inputPrivacyValueAllowContacts *instance = [[TLInputPrivacyRule$inputPrivacyValueAllowContacts alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLInputPrivacyRule$inputPrivacyValueAllowAll

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x184b35ceU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x21f0227fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputPrivacyRule$inputPrivacyValueAllowAll *instance = [[TLInputPrivacyRule$inputPrivacyValueAllowAll alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLInputPrivacyRule$inputPrivacyValueAllowUsers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x131cc67fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa41cc9faU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputPrivacyRule$inputPrivacyValueAllowUsers *instance = [[TLInputPrivacyRule$inputPrivacyValueAllowUsers alloc] init];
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

@implementation TLInputPrivacyRule$inputPrivacyValueDisallowContacts

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xba52007U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x636ee2e7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputPrivacyRule$inputPrivacyValueDisallowContacts *instance = [[TLInputPrivacyRule$inputPrivacyValueDisallowContacts alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLInputPrivacyRule$inputPrivacyValueDisallowAll

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd66b66c9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x23ab6caU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputPrivacyRule$inputPrivacyValueDisallowAll *instance = [[TLInputPrivacyRule$inputPrivacyValueDisallowAll alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLInputPrivacyRule$inputPrivacyValueDisallowUsers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x90110467U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5cbd45c8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputPrivacyRule$inputPrivacyValueDisallowUsers *instance = [[TLInputPrivacyRule$inputPrivacyValueDisallowUsers alloc] init];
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
