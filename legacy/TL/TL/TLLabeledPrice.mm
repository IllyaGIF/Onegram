#import "TLLabeledPrice.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLLabeledPrice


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

@implementation TLLabeledPrice$labeledPrice

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xcb296bf8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd13f0dd5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLLabeledPrice$labeledPrice *instance = [[TLLabeledPrice$labeledPrice alloc] init];
    [instance setLabel:metaObject->getString((int32_t)0xfb41709U)];
    [instance setAmount:metaObject->getInt64((int32_t)0x5d37edafU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.label;
        values->insert(std::make_pair((int32_t)0xfb41709U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.amount;
        values->insert(std::make_pair((int32_t)0x5d37edafU, slot));
    }
}

@end
