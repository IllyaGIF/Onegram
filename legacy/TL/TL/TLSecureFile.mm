#import "TLSecureFile.h"

@implementation TLSecureFile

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

@implementation TLSecureFile$secureFileEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x64199744U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x86e21919U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLSecureFile$secureFileEmpty *instance = [[TLSecureFile$secureFileEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLSecureFile$secureFile

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe0277a62U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x09ff393aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLSecureFile$secureFile *instance = [[TLSecureFile$secureFile alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    [instance setSize:metaObject->getInt32((int32_t)0x5a228f5eU)];
    [instance setDc_id:metaObject->getInt32((int32_t)0xae973dc4U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setFile_hash:metaObject->getBytes((int32_t)0xde1902e1U)];
    [instance setSecret:metaObject->getBytes((int32_t)0x6706b4b7U)];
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
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.size;
        values->insert(std::make_pair((int32_t)0x5a228f5eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.dc_id;
        values->insert(std::make_pair((int32_t)0xae973dc4U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.file_hash;
        values->insert(std::make_pair((int32_t)0xde1902e1U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.secret;
        values->insert(std::make_pair((int32_t)0x6706b4b7U, slot));
    }
}

@end
