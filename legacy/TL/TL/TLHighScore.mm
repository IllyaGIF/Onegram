#import "TLHighScore.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLHighScore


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

@implementation TLHighScore$highScore

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x58fffcd0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x60c9a4c9U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLHighScore$highScore *instance = [[TLHighScore$highScore alloc] init];
    [instance setPos:metaObject->getInt32((int32_t)0xc46b441cU)];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setScore:metaObject->getInt32((int32_t)0xe2546678U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pos;
        values->insert(std::make_pair((int32_t)0xc46b441cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.score;
        values->insert(std::make_pair((int32_t)0xe2546678U, slot));
    }
}

@end

