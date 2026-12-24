#import "TLRPCupload_saveBigFilePart.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCupload_saveBigFilePart

- (int)layerVersion
{
    return 9;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [NSNumber class];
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

@implementation TLRPCupload_saveBigFilePart$upload_saveBigFilePart

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xde7b673dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd80f6162U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCupload_saveBigFilePart$upload_saveBigFilePart *instance = [[TLRPCupload_saveBigFilePart$upload_saveBigFilePart alloc] init];
    [instance setFile_id:metaObject->getInt64((int32_t)0x9ce3ad26U)];
    [instance setFile_part:metaObject->getInt32((int32_t)0x79fe76b5U)];
    [instance setFile_total_parts:metaObject->getInt32((int32_t)0x2af67e99U)];
    [instance setBytes:metaObject->getBytes((int32_t)0xec5ef20aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.file_id;
        values->insert(std::make_pair((int32_t)0x9ce3ad26U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.file_part;
        values->insert(std::make_pair((int32_t)0x79fe76b5U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.file_total_parts;
        values->insert(std::make_pair((int32_t)0x2af67e99U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.bytes;
        values->insert(std::make_pair((int32_t)0xec5ef20aU, slot));
    }
}

@end
