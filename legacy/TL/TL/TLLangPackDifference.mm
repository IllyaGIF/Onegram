#import "TLLangPackDifference.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLLangPackDifference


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

@implementation TLLangPackDifference$langPackDifference

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf385c1f6U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x73802d72U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLLangPackDifference$langPackDifference *instance = [[TLLangPackDifference$langPackDifference alloc] init];
    [instance setLang_code:metaObject->getString((int32_t)0x2ccfcaf3U)];
    [instance setFrom_version:metaObject->getInt32((int32_t)0x75ff6a2fU)];
    [instance setVersion:metaObject->getInt32((int32_t)0x4ea810e9U)];
    [instance setStrings:metaObject->getArray((int32_t)0x1e032245U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.version;
        values->insert(std::make_pair((int32_t)0x4ea810e9U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.strings;
        values->insert(std::make_pair((int32_t)0x1e032245U, slot));
    }
}

@end
