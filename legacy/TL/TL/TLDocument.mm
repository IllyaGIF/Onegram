#import "TLDocument.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLPhotoSize.h"

@implementation TLDocument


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

@implementation TLDocument$documentEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x36f8c871U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1f0e5347U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLDocument$documentEmpty *instance = [[TLDocument$documentEmpty alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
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
}

@end

@implementation TLDocument$document

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x59534e4cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf1465b5fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLDocument$document *instance = [[TLDocument$document alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    [instance setFile_reference:metaObject->getBytes((int32_t)0x8bad663cU)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setMime_type:metaObject->getString((int32_t)0xcd8e470bU)];
    [instance setSize:metaObject->getInt32((int32_t)0x5a228f5eU)];
    [instance setThumb:metaObject->getObject((int32_t)0x712c4d9U)];
    [instance setDc_id:metaObject->getInt32((int32_t)0xae973dc4U)];
    [instance setAttributes:metaObject->getArray((int32_t)0xb339a07aU)];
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
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.file_reference;
        values->insert(std::make_pair((int32_t)0x8bad663cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.mime_type;
        values->insert(std::make_pair((int32_t)0xcd8e470bU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.size;
        values->insert(std::make_pair((int32_t)0x5a228f5eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.thumb;
        values->insert(std::make_pair((int32_t)0x712c4d9U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.dc_id;
        values->insert(std::make_pair((int32_t)0xae973dc4U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.attributes;
        values->insert(std::make_pair((int32_t)0xb339a07aU, slot));
    }
}

@end
