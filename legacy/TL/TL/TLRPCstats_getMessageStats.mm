#import "TLRPCstats_getMessageStats.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputChannel.h"
#import "TLstats_MessageStats.h"

@implementation TLRPCstats_getMessageStats

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return (int)0x7fe91c14U;
}

- (Class)responseClass
{
    return [TLstats_MessageStats class];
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

@implementation TLRPCstats_getMessageStats$stats_getMessageStats

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb6e0a3f5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x601bbf5bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCstats_getMessageStats$stats_getMessageStats *instance = [[TLRPCstats_getMessageStats$stats_getMessageStats alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
    [instance setMsg_id:metaObject->getInt32((int32_t)0xf1cc383fU)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.msg_id;
        values->insert(std::make_pair((int32_t)0xf1cc383fU, slot));
    }
}

@end
