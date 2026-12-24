#import "TLEncryptedFile.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLEncryptedFile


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

@implementation TLEncryptedFile$encryptedFileEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc21f497eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb946dbc2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLEncryptedFile$encryptedFileEmpty *instance = [[TLEncryptedFile$encryptedFileEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLEncryptedFile$encryptedFile

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4a70994cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbdb37017U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLEncryptedFile$encryptedFile *instance = [[TLEncryptedFile$encryptedFile alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    [instance setSize:metaObject->getInt32((int32_t)0x5a228f5eU)];
    [instance setDc_id:metaObject->getInt32((int32_t)0xae973dc4U)];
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
        slot.primitive.int32Value = self.key_fingerprint;
        values->insert(std::make_pair((int32_t)0x3633de43U, slot));
    }
}

@end
