#import "TLWallPaper.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLDocument.h"
#import "TLWallPaperSettings.h"

@implementation TLWallPaper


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

@implementation TLWallPaper$wallPaper

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa437c3edU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x29cac8ceU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLWallPaper$wallPaper *instance = [[TLWallPaper$wallPaper alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    [instance setSlug:metaObject->getString((int32_t)0x72835c9dU)];
    [instance setDocument:metaObject->getObject((int32_t)0xf1465b5fU)];
    [instance setSettings:metaObject->getObject((int32_t)0xb494353eU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.slug;
        values->insert(std::make_pair((int32_t)0x72835c9dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.document;
        values->insert(std::make_pair((int32_t)0xf1465b5fU, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.settings;
        values->insert(std::make_pair((int32_t)0xb494353eU, slot));
    }
}

@end

@implementation TLWallPaper$wallPaperSolid

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x63117f24U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x77a94375U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLWallPaper$wallPaperSolid *instance = [[TLWallPaper$wallPaperSolid alloc] init];
    [instance setN_id:metaObject->getInt32((int32_t)0x7a5601fbU)];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
    [instance setBg_color:metaObject->getInt32((int32_t)0xa262f32bU)];
    [instance setColor:metaObject->getInt32((int32_t)0xaee6bad0U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.bg_color;
        values->insert(std::make_pair((int32_t)0xa262f32bU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.color;
        values->insert(std::make_pair((int32_t)0xaee6bad0U, slot));
    }
}

@end

@implementation TLWallPaper$wallPaperNoFile

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe0804116U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb1fc5ee8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLWallPaper$wallPaperNoFile *instance = [[TLWallPaper$wallPaperNoFile alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setSettings:metaObject->getObject((int32_t)0xb494353eU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.settings;
        values->insert(std::make_pair((int32_t)0xb494353eU, slot));
    }
}

@end
