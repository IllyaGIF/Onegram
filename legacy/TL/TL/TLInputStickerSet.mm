#import "TLInputStickerSet.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLInputStickerSet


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

@implementation TLInputStickerSet$inputStickerSetEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xffb62b95U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x89555221U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputStickerSet$inputStickerSetEmpty *instance = [[TLInputStickerSet$inputStickerSetEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLInputStickerSet$inputStickerSetID

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9de7a269U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x51e3c528U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputStickerSet$inputStickerSetID *instance = [[TLInputStickerSet$inputStickerSetID alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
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
}

@end

@implementation TLInputStickerSet$inputStickerSetShortName

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x861cc8a0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x555e5c99U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputStickerSet$inputStickerSetShortName *instance = [[TLInputStickerSet$inputStickerSetShortName alloc] init];
    [instance setShort_name:metaObject->getString((int32_t)0xfccec594U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.short_name;
        values->insert(std::make_pair((int32_t)0xfccec594U, slot));
    }
}

@end
