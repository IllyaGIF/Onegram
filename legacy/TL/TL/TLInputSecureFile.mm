#import "TLInputSecureFile.h"

@implementation TLInputSecureFile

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

@implementation TLInputSecureFile$inputSecureFileUploaded

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3334b0f0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4a90394dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputSecureFile$inputSecureFileUploaded *instance = [[TLInputSecureFile$inputSecureFileUploaded alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setParts:metaObject->getInt32((int32_t)0xd88278edU)];
    [instance setMd5_checksum:metaObject->getString((int32_t)0x48bc9943U)];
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
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.parts;
        values->insert(std::make_pair((int32_t)0xd88278edU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.md5_checksum;
        values->insert(std::make_pair((int32_t)0x48bc9943U, slot));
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

@implementation TLInputSecureFile$inputSecureFile

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5367e5beU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8ac73306U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputSecureFile$inputSecureFile *instance = [[TLInputSecureFile$inputSecureFile alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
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
}

@end
