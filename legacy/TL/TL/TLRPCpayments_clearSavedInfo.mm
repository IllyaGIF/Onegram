#import "TLRPCpayments_clearSavedInfo.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCpayments_clearSavedInfo

- (int)layerVersion
{
    return 64;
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

@implementation TLRPCpayments_clearSavedInfo$payments_clearSavedInfo

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd83d70c1U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc8dfc792U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCpayments_clearSavedInfo$payments_clearSavedInfo *instance = [[TLRPCpayments_clearSavedInfo$payments_clearSavedInfo alloc] init];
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
