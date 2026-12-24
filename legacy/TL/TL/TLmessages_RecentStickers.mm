#import "TLmessages_RecentStickers.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLmessages_RecentStickers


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

@implementation TLmessages_RecentStickers$messages_recentStickersNotModified

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb17f890U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x880f146dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLmessages_RecentStickers$messages_recentStickersNotModified *instance = [[TLmessages_RecentStickers$messages_recentStickersNotModified alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLmessages_RecentStickers$messages_recentStickers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x22f3afb3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa7fdfb2fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_RecentStickers$messages_recentStickers *instance = [[TLmessages_RecentStickers$messages_recentStickers alloc] init];
    [instance setN_hash:metaObject->getInt32((int32_t)0xc152e470U)];
    [instance setPacks:metaObject->getArray((int32_t)0xfc361c6cU)];
    [instance setStickers:metaObject->getArray((int32_t)0x6863de1aU)];
    [instance setDates:metaObject->getArray((int32_t)0xe1eb12cbU)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.dates;
        values->insert(std::make_pair((int32_t)0xe1eb12cbU, slot));
    }
}

@end
