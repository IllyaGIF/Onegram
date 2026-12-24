#import "TLupload_WebFile.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLstorage_FileType.h"

@implementation TLupload_WebFile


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

@implementation TLupload_WebFile$upload_webFile

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x21e753bcU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x603a91fdU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLupload_WebFile$upload_webFile *instance = [[TLupload_WebFile$upload_webFile alloc] init];
    [instance setSize:metaObject->getInt32((int32_t)0x5a228f5eU)];
    [instance setMime_type:metaObject->getString((int32_t)0xcd8e470bU)];
    [instance setFile_type:metaObject->getObject((int32_t)0xa39cf6ebU)];
    [instance setMtime:metaObject->getInt32((int32_t)0x4384994eU)];
    [instance setBytes:metaObject->getBytes((int32_t)0xec5ef20aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.size;
        values->insert(std::make_pair((int32_t)0x5a228f5eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.mime_type;
        values->insert(std::make_pair((int32_t)0xcd8e470bU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.file_type;
        values->insert(std::make_pair((int32_t)0xa39cf6ebU, slot));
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
