#import "TLAccountDaysTTL.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLAccountDaysTTL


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

@implementation TLAccountDaysTTL$accountDaysTTL

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb8d0afdfU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2aca3801U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLAccountDaysTTL$accountDaysTTL *instance = [[TLAccountDaysTTL$accountDaysTTL alloc] init];
    [instance setDays:metaObject->getInt32((int32_t)0xce6cb313U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.days;
        values->insert(std::make_pair((int32_t)0xce6cb313U, slot));
    }
}

@end
