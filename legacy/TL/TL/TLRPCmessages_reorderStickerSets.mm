#import "TLRPCmessages_reorderStickerSets.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCmessages_reorderStickerSets

- (int)layerVersion
{
    return 56;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [NSNumber class];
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

@implementation TLRPCmessages_reorderStickerSets$messages_reorderStickerSets

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x78337739U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x76735d3aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_reorderStickerSets$messages_reorderStickerSets *instance = [[TLRPCmessages_reorderStickerSets$messages_reorderStickerSets alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setOrder:metaObject->getArray((int32_t)0x40fe6817U)];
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
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.order;
        values->insert(std::make_pair((int32_t)0x40fe6817U, slot));
    }
}

@end
