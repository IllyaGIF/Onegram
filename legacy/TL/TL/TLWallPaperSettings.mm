#import "TLWallPaperSettings.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLWallPaperSettings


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

@implementation TLWallPaperSettings$wallPaperSettings

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x372efcd0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1f1ea79eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLWallPaperSettings$wallPaperSettings *instance = [[TLWallPaperSettings$wallPaperSettings alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setBackground_color:metaObject->getInt32((int32_t)0xa4317d18U)];
    [instance setSecond_background_color:metaObject->getInt32((int32_t)0x1d1adbe4U)];
    [instance setThird_background_color:metaObject->getInt32((int32_t)0x8cf4bc59U)];
    [instance setFourth_background_color:metaObject->getInt32((int32_t)0x312f211aU)];
    [instance setIntensity:metaObject->getInt32((int32_t)0x7c594696U)];
    [instance setRotation:metaObject->getInt32((int32_t)0x48401951U)];
    [instance setEmoticon:metaObject->getString((int32_t)0x9458ad3aU)];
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
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.background_color;
        values->insert(std::make_pair((int32_t)0xa4317d18U, slot));
    }
    if ((self.flags >> 4) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.second_background_color;
        values->insert(std::make_pair((int32_t)0x1d1adbe4U, slot));
    }
    if ((self.flags >> 5) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.third_background_color;
        values->insert(std::make_pair((int32_t)0x8cf4bc59U, slot));
    }
    if ((self.flags >> 6) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.fourth_background_color;
        values->insert(std::make_pair((int32_t)0x312f211aU, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.intensity;
        values->insert(std::make_pair((int32_t)0x7c594696U, slot));
    }
    if ((self.flags >> 4) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.rotation;
        values->insert(std::make_pair((int32_t)0x48401951U, slot));
    }
    if ((self.flags >> 7) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.emoticon;
        values->insert(std::make_pair((int32_t)0x9458ad3aU, slot));
    }
}

@end
