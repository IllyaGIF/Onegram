#import "TLDocumentAttribute.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputStickerSet.h"
#import "TLMaskCoords.h"

@implementation TLDocumentAttribute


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

@implementation TLDocumentAttribute$documentAttributeImageSize

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6c37c15cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9b6d8cddU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLDocumentAttribute$documentAttributeImageSize *instance = [[TLDocumentAttribute$documentAttributeImageSize alloc] init];
    [instance setW:metaObject->getInt32((int32_t)0x98407fc3U)];
    [instance setH:metaObject->getInt32((int32_t)0x27243f49U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.w;
        values->insert(std::make_pair((int32_t)0x98407fc3U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.h;
        values->insert(std::make_pair((int32_t)0x27243f49U, slot));
    }
}

@end

@implementation TLDocumentAttribute$documentAttributeAnimated

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x11b58939U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb1b0af2cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLDocumentAttribute$documentAttributeAnimated *instance = [[TLDocumentAttribute$documentAttributeAnimated alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLDocumentAttribute$documentAttributeFilename

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x15590068U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xcddece5fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLDocumentAttribute$documentAttributeFilename *instance = [[TLDocumentAttribute$documentAttributeFilename alloc] init];
    [instance setFile_name:metaObject->getString((int32_t)0x3fa248c4U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.file_name;
        values->insert(std::make_pair((int32_t)0x3fa248c4U, slot));
    }
}

@end

@implementation TLDocumentAttribute$documentAttributeStickerMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x21122b4cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1cbf90c3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLDocumentAttribute$documentAttributeStickerMeta *instance = [[TLDocumentAttribute$documentAttributeStickerMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setAlt:metaObject->getString((int32_t)0xe86810ffU)];
    [instance setStickerset:metaObject->getObject((int32_t)0xaac37694U)];
    [instance setMask_coords:metaObject->getObject((int32_t)0x84cb27adU)];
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
        slot.nativeObject = self.alt;
        values->insert(std::make_pair((int32_t)0xe86810ffU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.stickerset;
        values->insert(std::make_pair((int32_t)0xaac37694U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.mask_coords;
        values->insert(std::make_pair((int32_t)0x84cb27adU, slot));
    }
}

@end

@implementation TLDocumentAttribute$documentAttributeHasStickers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9801d2f7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2865c028U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLDocumentAttribute$documentAttributeHasStickers *instance = [[TLDocumentAttribute$documentAttributeHasStickers alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLDocumentAttribute$documentAttributeVideo

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xef02ce6U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbd5974efU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLDocumentAttribute$documentAttributeVideo *instance = [[TLDocumentAttribute$documentAttributeVideo alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setDuration:metaObject->getInt32((int32_t)0xac00f752U)];
    [instance setW:metaObject->getInt32((int32_t)0x98407fc3U)];
    [instance setH:metaObject->getInt32((int32_t)0x27243f49U)];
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
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.duration;
        values->insert(std::make_pair((int32_t)0xac00f752U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.w;
        values->insert(std::make_pair((int32_t)0x98407fc3U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.h;
        values->insert(std::make_pair((int32_t)0x27243f49U, slot));
    }
}

@end
