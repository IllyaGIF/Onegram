#import "TLRPCping_delay_disconnect.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLPong.h"

@implementation TLRPCping_delay_disconnect

- (int)layerVersion
{
    return 0;
}

- (int)impliedResponseSignature
{
    return (int)0x347773c5U;
}

- (Class)responseClass
{
    return [TLPong class];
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

@implementation TLRPCping_delay_disconnect$ping_delay_disconnect

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf3427b8cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x14c36a18U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCping_delay_disconnect$ping_delay_disconnect *instance = [[TLRPCping_delay_disconnect$ping_delay_disconnect alloc] init];
    [instance setPing_id:metaObject->getInt64((int32_t)0x357f0145U)];
    [instance setDisconnect_delay:metaObject->getInt32((int32_t)0x10283039U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.ping_id;
        values->insert(std::make_pair((int32_t)0x357f0145U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.disconnect_delay;
        values->insert(std::make_pair((int32_t)0x10283039U, slot));
    }
}

@end
