#import "TLRPCpremium_getBoostsStatus.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLpremium_BoostsStatus.h"

@implementation TLRPCpremium_getBoostsStatus

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return (int)0x4959427aU;
}

- (Class)responseClass
{
    return [TLpremium_BoostsStatus class];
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

@implementation TLRPCpremium_getBoostsStatus$premium_getBoostsStatus

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x42f1f61U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa56e56e1U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCpremium_getBoostsStatus$premium_getBoostsStatus *instance = [[TLRPCpremium_getBoostsStatus$premium_getBoostsStatus alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.peer;
        values->insert(std::make_pair((int32_t)0x9344c37dU, slot));
    }
}

@end
