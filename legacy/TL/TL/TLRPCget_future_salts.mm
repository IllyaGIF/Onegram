#import "TLRPCget_future_salts.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLFutureSalts.h"

@implementation TLRPCget_future_salts

- (int)layerVersion
{
    return 0;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLFutureSalts class];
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

@implementation TLRPCget_future_salts$get_future_salts

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb921bd04U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb96ee025U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCget_future_salts$get_future_salts *instance = [[TLRPCget_future_salts$get_future_salts alloc] init];
    [instance setNum:metaObject->getInt32((int32_t)0x8d554573U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.num;
        values->insert(std::make_pair((int32_t)0x8d554573U, slot));
    }
}

@end
