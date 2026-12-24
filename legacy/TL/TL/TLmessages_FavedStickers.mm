#import "TLmessages_FavedStickers.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLmessages_FavedStickers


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

@implementation TLmessages_FavedStickers$messages_favedStickersNotModified

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9e8fa6d3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x6073413dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLmessages_FavedStickers$messages_favedStickersNotModified *instance = [[TLmessages_FavedStickers$messages_favedStickersNotModified alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLmessages_FavedStickers$messages_favedStickers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf37f2f16U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x12ed18deU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_FavedStickers$messages_favedStickers *instance = [[TLmessages_FavedStickers$messages_favedStickers alloc] init];
    [instance setN_hash:metaObject->getInt32((int32_t)0xc152e470U)];
    [instance setPacks:metaObject->getArray((int32_t)0xfc361c6cU)];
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
        slot.nativeObject = self.packs;
        values->insert(std::make_pair((int32_t)0xfc361c6cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.stickers;
        values->insert(std::make_pair((int32_t)0x6863de1aU, slot));
    }
}

@end
