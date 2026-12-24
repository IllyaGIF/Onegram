#import "TLSecurePlainData.h"

@implementation TLSecurePlainData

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

@implementation TLSecurePlainData$securePlainPhone

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7d6099ddU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x914f7eadU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLSecurePlainData$securePlainPhone *instance = [[TLSecurePlainData$securePlainPhone alloc] init];
    [instance setPhone:metaObject->getString((int32_t)0x9e6a8d86U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.phone;
        values->insert(std::make_pair((int32_t)0x9e6a8d86U, slot));
    }
}

@end

@implementation TLSecurePlainData$securePlainEmail

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x21ec5a5fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb1dfe11dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLSecurePlainData$securePlainEmail *instance = [[TLSecurePlainData$securePlainEmail alloc] init];
    [instance setEmail:metaObject->getString((int32_t)0x5b2095e7U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.email;
        values->insert(std::make_pair((int32_t)0x5b2095e7U, slot));
    }
}

@end
