#import "TLRPCstats_getMegagroupStats.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputChannel.h"
#import "TLstats_MegagroupStats.h"

@implementation TLRPCstats_getMegagroupStats

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return (int)0xef7ff916U;
}

- (Class)responseClass
{
    return [TLstats_MegagroupStats class];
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

@implementation TLRPCstats_getMegagroupStats$stats_getMegagroupStats

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xdcdf8607U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7cfa2bdcU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCstats_getMegagroupStats$stats_getMegagroupStats *instance = [[TLRPCstats_getMegagroupStats$stats_getMegagroupStats alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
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
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.channel;
        values->insert(std::make_pair((int32_t)0xe11f3d41U, slot));
    }
}

@end
