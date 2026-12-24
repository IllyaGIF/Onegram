#import "TLauth_SentCodeType.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLauth_SentCodeType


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

@implementation TLauth_SentCodeType$auth_sentCodeTypeApp

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3dbb5986U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x435260a8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLauth_SentCodeType$auth_sentCodeTypeApp *instance = [[TLauth_SentCodeType$auth_sentCodeTypeApp alloc] init];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLauth_SentCodeType$auth_sentCodeTypeSms

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc000bba2U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb96de300U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLauth_SentCodeType$auth_sentCodeTypeSms *instance = [[TLauth_SentCodeType$auth_sentCodeTypeSms alloc] init];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLauth_SentCodeType$auth_sentCodeTypeCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5353e5a7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7028cf80U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLauth_SentCodeType$auth_sentCodeTypeCall *instance = [[TLauth_SentCodeType$auth_sentCodeTypeCall alloc] init];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLauth_SentCodeType$auth_sentCodeTypeFlashCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xab03c6d9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5bb63a1U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLauth_SentCodeType$auth_sentCodeTypeFlashCall *instance = [[TLauth_SentCodeType$auth_sentCodeTypeFlashCall alloc] init];
    [instance setPattern:metaObject->getString((int32_t)0x79346463U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.pattern;
        values->insert(std::make_pair((int32_t)0x79346463U, slot));
    }
}

@end
