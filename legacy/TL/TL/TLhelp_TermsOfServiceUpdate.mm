#import "TLhelp_TermsOfServiceUpdate.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"
#import "TLhelp_TermsOfService.h"


@implementation TLhelp_TermsOfServiceUpdate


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

@implementation TLhelp_TermsOfServiceUpdate$help_termsOfServiceUpdateEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe3309f7fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x400e1037U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLhelp_TermsOfServiceUpdate$help_termsOfServiceUpdateEmpty *instance = [[TLhelp_TermsOfServiceUpdate$help_termsOfServiceUpdateEmpty alloc] init];
    [instance setExpires:metaObject->getInt32((int32_t)0x4743fb6bU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.expires;
        values->insert(std::make_pair((int32_t)0x4743fb6bU, slot));
    }
}

@end

@implementation TLhelp_TermsOfServiceUpdate$help_termsOfServiceUpdate

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x28ecf961U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1170b6d4U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLhelp_TermsOfServiceUpdate$help_termsOfServiceUpdate *instance = [[TLhelp_TermsOfServiceUpdate$help_termsOfServiceUpdate alloc] init];
    [instance setExpires:metaObject->getInt32((int32_t)0x4743fb6bU)];
    [instance setTerms_of_service:metaObject->getObject((int32_t)0xfac33343U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.expires;
        values->insert(std::make_pair((int32_t)0x4743fb6bU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.terms_of_service;
        values->insert(std::make_pair((int32_t)0xfac33343U, slot));
    }
}

@end
