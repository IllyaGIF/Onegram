#import "TLRichText.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLRichText.h"

@implementation TLRichText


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

@implementation TLRichText$textEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xdc3d824fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x161255aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRichText$textEmpty *instance = [[TLRichText$textEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLRichText$textPlain

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x744694e0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbc9c9c54U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRichText$textPlain *instance = [[TLRichText$textPlain alloc] init];
    [instance setText:metaObject->getString((int32_t)0x94f1580dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
}

@end

@implementation TLRichText$textBold

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6724abc4U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa8b7999dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRichText$textBold *instance = [[TLRichText$textBold alloc] init];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
}

@end

@implementation TLRichText$textItalic

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd912a59cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x83a88724U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRichText$textItalic *instance = [[TLRichText$textItalic alloc] init];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
}

@end

@implementation TLRichText$textUnderline

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc12622c4U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbd3ac160U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRichText$textUnderline *instance = [[TLRichText$textUnderline alloc] init];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
}

@end

@implementation TLRichText$textStrike

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9bf8bb95U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x91885697U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRichText$textStrike *instance = [[TLRichText$textStrike alloc] init];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
}

@end

@implementation TLRichText$textFixed

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6c3f19b9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8ecfe758U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRichText$textFixed *instance = [[TLRichText$textFixed alloc] init];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
}

@end

@implementation TLRichText$textUrl

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3c2884c1U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe0e8b8d3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRichText$textUrl *instance = [[TLRichText$textUrl alloc] init];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    [instance setUrl:metaObject->getString((int32_t)0xeaf7861eU)];
    [instance setWebpage_id:metaObject->getInt64((int32_t)0xcf81f3fU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.url;
        values->insert(std::make_pair((int32_t)0xeaf7861eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.webpage_id;
        values->insert(std::make_pair((int32_t)0xcf81f3fU, slot));
    }
}

@end

@implementation TLRichText$textEmail

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xde5a0dd6U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe5503523U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRichText$textEmail *instance = [[TLRichText$textEmail alloc] init];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    [instance setEmail:metaObject->getString((int32_t)0x5b2095e7U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.email;
        values->insert(std::make_pair((int32_t)0x5b2095e7U, slot));
    }
}

@end

@implementation TLRichText$textConcat

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7e6260d7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe17b82eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRichText$textConcat *instance = [[TLRichText$textConcat alloc] init];
    [instance setTexts:metaObject->getArray((int32_t)0x8c957ffaU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.texts;
        values->insert(std::make_pair((int32_t)0x8c957ffaU, slot));
    }
}

@end
