#import "TLRPCaccount_updateDeviceLocked.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCaccount_updateDeviceLocked

- (int)layerVersion
{
    return 22;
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

@implementation TLRPCaccount_updateDeviceLocked$account_updateDeviceLocked

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x38df3532U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x24bb22afU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCaccount_updateDeviceLocked$account_updateDeviceLocked *instance = [[TLRPCaccount_updateDeviceLocked$account_updateDeviceLocked alloc] init];
    [instance setPeriod:metaObject->getInt32((int32_t)0xc19ffb71U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.period;
        values->insert(std::make_pair((int32_t)0xc19ffb71U, slot));
    }
}

@end
