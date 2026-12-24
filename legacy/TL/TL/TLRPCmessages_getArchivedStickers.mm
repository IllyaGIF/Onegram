#import "TLRPCmessages_getArchivedStickers.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLmessages_ArchivedStickers.h"

@implementation TLRPCmessages_getArchivedStickers

- (int)layerVersion
{
    return 56;
}

- (int)impliedResponseSignature
{
    return (int)0x4fcba9c8U;
}

- (Class)responseClass
{
    return [TLmessages_ArchivedStickers class];
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (int32_t)TLconstructorName
{
    return 0;
}

- (int32_t)TLconstructorSignature
{
    return 0;
}

@end

@implementation TLRPCmessages_getArchivedStickers$messages_getArchivedStickers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x57f17692U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbda87060U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_getArchivedStickers$messages_getArchivedStickers *instance = [[TLRPCmessages_getArchivedStickers$messages_getArchivedStickers alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setOffset_id:metaObject->getInt64((int32_t)0x1120a8cdU)];
    [instance setLimit:metaObject->getInt32((int32_t)0xb8433fcaU)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.offset_id;
        values->insert(std::make_pair((int32_t)0x1120a8cdU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.limit;
        values->insert(std::make_pair((int32_t)0xb8433fcaU, slot));
    }
}

@end
