#import "TLRPCmessages_readFeaturedStickers.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCmessages_readFeaturedStickers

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

@implementation TLRPCmessages_readFeaturedStickers$messages_readFeaturedStickers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5b118126U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc174e83bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_readFeaturedStickers$messages_readFeaturedStickers *instance = [[TLRPCmessages_readFeaturedStickers$messages_readFeaturedStickers alloc] init];
    [instance setN_id:metaObject->getArray((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end
