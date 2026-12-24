#import "TLInputEncryptedFile.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLInputEncryptedFile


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

@implementation TLInputEncryptedFile$inputEncryptedFileEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1837c364U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5ade6b35U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputEncryptedFile$inputEncryptedFileEmpty *instance = [[TLInputEncryptedFile$inputEncryptedFileEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLInputEncryptedFile$inputEncryptedFileUploaded

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x64bd0306U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa2934e84U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputEncryptedFile$inputEncryptedFileUploaded *instance = [[TLInputEncryptedFile$inputEncryptedFileUploaded alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setParts:metaObject->getInt32((int32_t)0xd88278edU)];
    [instance setMd5_checksum:metaObject->getString((int32_t)0x48bc9943U)];
    [instance setKey_fingerprint:metaObject->getInt32((int32_t)0x3633de43U)];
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
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.key_fingerprint;
        values->insert(std::make_pair((int32_t)0x3633de43U, slot));
    }
}

@end

@implementation TLInputEncryptedFile$inputEncryptedFile

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5a17b5e5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd60eda43U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputEncryptedFile$inputEncryptedFile *instance = [[TLInputEncryptedFile$inputEncryptedFile alloc] init];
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

@implementation TLInputEncryptedFile$inputEncryptedFileBigUploaded

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2dc173c8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb131c22bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputEncryptedFile$inputEncryptedFileBigUploaded *instance = [[TLInputEncryptedFile$inputEncryptedFileBigUploaded alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setParts:metaObject->getInt32((int32_t)0xd88278edU)];
    [instance setKey_fingerprint:metaObject->getInt32((int32_t)0x3633de43U)];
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
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.key_fingerprint;
        values->insert(std::make_pair((int32_t)0x3633de43U, slot));
    }
}

@end
