#import "TLPageListOrderedItem.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLRichText.h"

@implementation TLPageListOrderedItem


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

@implementation TLPageListOrderedItem$pageListOrderedItemText

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x15031189U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x6e157512U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageListOrderedItem$pageListOrderedItemText *instance = [[TLPageListOrderedItem$pageListOrderedItemText alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setNum:metaObject->getString((int32_t)0x8d554573U)];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    [instance setValue:metaObject->getInt32((int32_t)0xf348b8d4U)];
    [instance setN_type:metaObject->getString((int32_t)0x9211ab0aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.num;
        values->insert(std::make_pair((int32_t)0x8d554573U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.value;
        values->insert(std::make_pair((int32_t)0xf348b8d4U, slot));
    }
    if ((self.flags >> 4) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.n_type;
        values->insert(std::make_pair((int32_t)0x9211ab0aU, slot));
    }
}

@end

@implementation TLPageListOrderedItem$pageListOrderedItemBlocks

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8ff2d5f0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa0648b6fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageListOrderedItem$pageListOrderedItemBlocks *instance = [[TLPageListOrderedItem$pageListOrderedItemBlocks alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setNum:metaObject->getString((int32_t)0x8d554573U)];
    [instance setBlocks:metaObject->getArray((int32_t)0x277ee766U)];
    [instance setValue:metaObject->getInt32((int32_t)0xf348b8d4U)];
    [instance setN_type:metaObject->getString((int32_t)0x9211ab0aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.num;
        values->insert(std::make_pair((int32_t)0x8d554573U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.blocks;
        values->insert(std::make_pair((int32_t)0x277ee766U, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.value;
        values->insert(std::make_pair((int32_t)0xf348b8d4U, slot));
    }
    if ((self.flags >> 4) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.n_type;
        values->insert(std::make_pair((int32_t)0x9211ab0aU, slot));
    }
}

@end
