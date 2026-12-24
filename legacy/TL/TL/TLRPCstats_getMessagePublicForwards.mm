#import "TLRPCstats_getMessagePublicForwards.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputChannel.h"
#import "TLstats_PublicForwards.h"

@implementation TLRPCstats_getMessagePublicForwards

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return (int)0x93037e20U;
}

- (Class)responseClass
{
    return [TLstats_PublicForwards class];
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

@implementation TLRPCstats_getMessagePublicForwards$stats_getMessagePublicForwards

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5f150144U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x459819e9U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCstats_getMessagePublicForwards$stats_getMessagePublicForwards *instance = [[TLRPCstats_getMessagePublicForwards$stats_getMessagePublicForwards alloc] init];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
    [instance setMsg_id:metaObject->getInt32((int32_t)0xf1cc383fU)];
    [instance setOffset:metaObject->getString((int32_t)0xfc56269U)];
    [instance setLimit:metaObject->getInt32((int32_t)0xb8433fcaU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.limit;
        values->insert(std::make_pair((int32_t)0xb8433fcaU, slot));
    }
}

@end
