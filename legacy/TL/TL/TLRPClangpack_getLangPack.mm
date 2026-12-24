#import "TLRPClangpack_getLangPack.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLLangPackDifference.h"

@implementation TLRPClangpack_getLangPack

- (int)layerVersion
{
    return 228;
}

- (int)impliedResponseSignature
{
    return (int)0xf385c1f6U;
}

- (Class)responseClass
{
    return [TLLangPackDifference class];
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

@implementation TLRPClangpack_getLangPack$langpack_getLangPack

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf2f2330aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2810501dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPClangpack_getLangPack$langpack_getLangPack *instance = [[TLRPClangpack_getLangPack$langpack_getLangPack alloc] init];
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
