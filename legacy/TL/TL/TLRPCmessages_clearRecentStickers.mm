#import "TLRPCmessages_clearRecentStickers.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCmessages_clearRecentStickers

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

@implementation TLRPCmessages_clearRecentStickers$messages_clearRecentStickers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8999602dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1e42a52fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_clearRecentStickers$messages_clearRecentStickers *instance = [[TLRPCmessages_clearRecentStickers$messages_clearRecentStickers alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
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
}

@end
