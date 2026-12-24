#import "TLLangPackLanguage.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLLangPackLanguage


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

@implementation TLLangPackLanguage$langPackLanguage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xeeca5ce3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9eb9f3dfU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLLangPackLanguage$langPackLanguage *instance = [[TLLangPackLanguage$langPackLanguage alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setName:metaObject->getString((int32_t)0x798b364aU)];
    [instance setNative_name:metaObject->getString((int32_t)0x21099e20U)];
    [instance setLang_code:metaObject->getString((int32_t)0x2ccfcaf3U)];
    [instance setBase_lang_code:metaObject->getString((int32_t)0x9148333cU)];
    [instance setPlural_code:metaObject->getString((int32_t)0xd8c9d209U)];
    [instance setStrings_count:metaObject->getInt32((int32_t)0xa411604fU)];
    [instance setTranslated_count:metaObject->getInt32((int32_t)0x297420bfU)];
    [instance setTranslations_url:metaObject->getString((int32_t)0x673795baU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.name;
        values->insert(std::make_pair((int32_t)0x798b364aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.native_name;
        values->insert(std::make_pair((int32_t)0x21099e20U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.lang_code;
        values->insert(std::make_pair((int32_t)0x2ccfcaf3U, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.base_lang_code;
        values->insert(std::make_pair((int32_t)0x9148333cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.plural_code;
        values->insert(std::make_pair((int32_t)0xd8c9d209U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.strings_count;
        values->insert(std::make_pair((int32_t)0xa411604fU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.translated_count;
        values->insert(std::make_pair((int32_t)0x297420bfU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.translations_url;
        values->insert(std::make_pair((int32_t)0x673795baU, slot));
    }
}

@end
