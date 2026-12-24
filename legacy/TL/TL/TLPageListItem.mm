#import "TLPageListItem.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLRichText.h"

@implementation TLPageListItem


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

@implementation TLPageListItem$pageListItemText

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2f58683cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1908c612U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageListItem$pageListItemText *instance = [[TLPageListItem$pageListItemText alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
}

@end

@implementation TLPageListItem$pageListItemBlocks

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x63ca67aaU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf0bb87f5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageListItem$pageListItemBlocks *instance = [[TLPageListItem$pageListItemBlocks alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setBlocks:metaObject->getArray((int32_t)0x277ee766U)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.blocks;
        values->insert(std::make_pair((int32_t)0x277ee766U, slot));
    }
}

@end
