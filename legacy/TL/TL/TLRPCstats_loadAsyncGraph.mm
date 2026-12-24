#import "TLRPCstats_loadAsyncGraph.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLStatsGraph.h"

@implementation TLRPCstats_loadAsyncGraph

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLStatsGraph class];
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

@implementation TLRPCstats_loadAsyncGraph$stats_loadAsyncGraph

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x621d5fa0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa7a22cf7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCstats_loadAsyncGraph$stats_loadAsyncGraph *instance = [[TLRPCstats_loadAsyncGraph$stats_loadAsyncGraph alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setToken:metaObject->getString((int32_t)0x1e8aa3f5U)];
    [instance setX:metaObject->getInt64((int32_t)0x274fb0c3U)];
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
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.token;
        values->insert(std::make_pair((int32_t)0x1e8aa3f5U, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.x;
        values->insert(std::make_pair((int32_t)0x274fb0c3U, slot));
    }
}

@end
