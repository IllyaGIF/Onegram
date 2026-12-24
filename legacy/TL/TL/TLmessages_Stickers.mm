#import "TLmessages_Stickers.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLmessages_Stickers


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

@implementation TLmessages_Stickers$messages_stickersNotModified

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf1749a22U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1f8c5fc8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLmessages_Stickers$messages_stickersNotModified *instance = [[TLmessages_Stickers$messages_stickersNotModified alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLmessages_Stickers$messages_stickers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe4599bbdU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4aa7363eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_Stickers$messages_stickers *instance = [[TLmessages_Stickers$messages_stickers alloc] init];
    [instance setN_hash:metaObject->getInt32((int32_t)0xc152e470U)];
    [instance setStickers:metaObject->getArray((int32_t)0x6863de1aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.n_hash;
        values->insert(std::make_pair((int32_t)0xc152e470U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.stickers;
        values->insert(std::make_pair((int32_t)0x6863de1aU, slot));
    }
}

@end
