#import "TLInputFile.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLInputFile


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

@implementation TLInputFile$inputFile

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf52ff27fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x6e120a40U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputFile$inputFile *instance = [[TLInputFile$inputFile alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setParts:metaObject->getInt32((int32_t)0xd88278edU)];
    [instance setName:metaObject->getString((int32_t)0x798b364aU)];
    [instance setMd5_checksum:metaObject->getString((int32_t)0x48bc9943U)];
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
        slot.nativeObject = self.name;
        values->insert(std::make_pair((int32_t)0x798b364aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.md5_checksum;
        values->insert(std::make_pair((int32_t)0x48bc9943U, slot));
    }
}

@end

@implementation TLInputFile$inputFileBig

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xfa4f0bb5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xdef02630U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputFile$inputFileBig *instance = [[TLInputFile$inputFileBig alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setParts:metaObject->getInt32((int32_t)0xd88278edU)];
    [instance setName:metaObject->getString((int32_t)0x798b364aU)];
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
        slot.nativeObject = self.name;
        values->insert(std::make_pair((int32_t)0x798b364aU, slot));
    }
}

@end
