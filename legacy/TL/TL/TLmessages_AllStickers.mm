#import "TLmessages_AllStickers.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLmessages_AllStickers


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

@implementation TLmessages_AllStickers$messages_allStickersNotModified

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe86602c3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x459e0091U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLmessages_AllStickers$messages_allStickersNotModified *instance = [[TLmessages_AllStickers$messages_allStickersNotModified alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLmessages_AllStickers$messages_allStickers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xedfd405fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x80e65716U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_AllStickers$messages_allStickers *instance = [[TLmessages_AllStickers$messages_allStickers alloc] init];
    [instance setN_hash:metaObject->getInt32((int32_t)0xc152e470U)];
    [instance setSets:metaObject->getArray((int32_t)0xc535ffc6U)];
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
        slot.nativeObject = self.sets;
        values->insert(std::make_pair((int32_t)0xc535ffc6U, slot));
    }
}

@end
