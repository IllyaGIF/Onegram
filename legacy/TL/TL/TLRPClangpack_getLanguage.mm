#import "TLRPClangpack_getLanguage.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLLangPackLanguage.h"

@implementation TLRPClangpack_getLanguage

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return (int)0xeeca5ce3U;
}

- (Class)responseClass
{
    return [TLLangPackLanguage class];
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

@implementation TLRPClangpack_getLanguage$langpack_getLanguage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6a596502U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4bdd20c3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPClangpack_getLanguage$langpack_getLanguage *instance = [[TLRPClangpack_getLanguage$langpack_getLanguage alloc] init];
    [instance setLang_pack:metaObject->getString((int32_t)0x7579bab3U)];
    [instance setLang_code:metaObject->getString((int32_t)0x2ccfcaf3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.lang_pack;
        values->insert(std::make_pair((int32_t)0x7579bab3U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.lang_code;
        values->insert(std::make_pair((int32_t)0x2ccfcaf3U, slot));
    }
}

@end
