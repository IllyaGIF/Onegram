#import "TLRPCping.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLPong.h"

@implementation TLRPCping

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

@implementation TLRPCping$ping

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7abe77ecU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa93c6200U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCping$ping *instance = [[TLRPCping$ping alloc] init];
    [instance setPing_id:metaObject->getInt64((int32_t)0x357f0145U)];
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
}

@end
