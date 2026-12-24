#import "TLRPClangpack_getDifference.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLLangPackDifference.h"

@implementation TLRPClangpack_getDifference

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

@implementation TLRPClangpack_getDifference$langpack_getDifference

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xcd984aa5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8b088c1U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPClangpack_getDifference$langpack_getDifference *instance = [[TLRPClangpack_getDifference$langpack_getDifference alloc] init];
    [instance setLang_pack:metaObject->getString((int32_t)0x7579bab3U)];
    [instance setLang_code:metaObject->getString((int32_t)0x2ccfcaf3U)];
    [instance setFrom_version:metaObject->getInt32((int32_t)0x75ff6a2fU)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.from_version;
        values->insert(std::make_pair((int32_t)0x75ff6a2fU, slot));
    }
}

@end
