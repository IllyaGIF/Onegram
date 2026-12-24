#import "TLmessages_ArchivedStickers.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLmessages_ArchivedStickers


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

@implementation TLmessages_ArchivedStickers$messages_archivedStickers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4fcba9c8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3a4e4c46U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_ArchivedStickers$messages_archivedStickers *instance = [[TLmessages_ArchivedStickers$messages_archivedStickers alloc] init];
    [instance setCount:metaObject->getInt32((int32_t)0x5fa6aa74U)];
    [instance setSets:metaObject->getArray((int32_t)0xc535ffc6U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.count;
        values->insert(std::make_pair((int32_t)0x5fa6aa74U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.sets;
        values->insert(std::make_pair((int32_t)0xc535ffc6U, slot));
    }
}

@end
