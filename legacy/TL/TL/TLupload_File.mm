#import "TLupload_File.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLstorage_FileType.h"

@implementation TLupload_File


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

@implementation TLupload_File$upload_file

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x96a18d5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3c40a687U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLupload_File$upload_file *instance = [[TLupload_File$upload_file alloc] init];
    [instance setType:metaObject->getObject((int32_t)0x9211ab0aU)];
    [instance setMtime:metaObject->getInt32((int32_t)0x4384994eU)];
    [instance setBytes:metaObject->getBytes((int32_t)0xec5ef20aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.type;
        values->insert(std::make_pair((int32_t)0x9211ab0aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.mtime;
        values->insert(std::make_pair((int32_t)0x4384994eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.bytes;
        values->insert(std::make_pair((int32_t)0xec5ef20aU, slot));
    }
}

@end

@implementation TLupload_File$upload_fileCdnRedirect

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf18cda44U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbb7ed5f1U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLupload_File$upload_fileCdnRedirect *instance = [[TLupload_File$upload_fileCdnRedirect alloc] init];
    [instance setDc_id:metaObject->getInt32((int32_t)0xae973dc4U)];
    [instance setFile_token:metaObject->getBytes((int32_t)0x12624663U)];
    [instance setEncryption_key:metaObject->getBytes((int32_t)0x6b414b69U)];
    [instance setEncryption_iv:metaObject->getBytes((int32_t)0x551a79cfU)];
    [instance setFile_hashes:metaObject->getArray((int32_t)0xdcd1331eU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.dc_id;
        values->insert(std::make_pair((int32_t)0xae973dc4U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.file_token;
        values->insert(std::make_pair((int32_t)0x12624663U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.encryption_key;
        values->insert(std::make_pair((int32_t)0x6b414b69U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.encryption_iv;
        values->insert(std::make_pair((int32_t)0x551a79cfU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.file_hashes;
        values->insert(std::make_pair((int32_t)0xdcd1331eU, slot));
    }
}

@end
