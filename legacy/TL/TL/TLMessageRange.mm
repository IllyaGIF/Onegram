#import "TLMessageRange.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLMessageRange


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

@implementation TLMessageRange$messageRange

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xae30253U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbb35ae8eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageRange$messageRange *instance = [[TLMessageRange$messageRange alloc] init];
    [instance setMin_id:metaObject->getInt32((int32_t)0x52b518c0U)];
    [instance setMax_id:metaObject->getInt32((int32_t)0xe2c00aceU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.min_id;
        values->insert(std::make_pair((int32_t)0x52b518c0U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.max_id;
        values->insert(std::make_pair((int32_t)0xe2c00aceU, slot));
    }
}

@end
