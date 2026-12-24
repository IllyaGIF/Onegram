#import "TLRPCphone_toggleGroupCallStartSubscription.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputGroupCall.h"
#import "TLUpdates.h"

@implementation TLRPCphone_toggleGroupCallStartSubscription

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
    return [TLUpdates class];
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

@implementation TLRPCphone_toggleGroupCallStartSubscription$phone_toggleGroupCallStartSubscription

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x219c34e6U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xde24c9f2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_toggleGroupCallStartSubscription$phone_toggleGroupCallStartSubscription *instance = [[TLRPCphone_toggleGroupCallStartSubscription$phone_toggleGroupCallStartSubscription alloc] init];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
    [instance setSubscribed:metaObject->getBool((int32_t)0x44aa8badU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.call;
        values->insert(std::make_pair((int32_t)0xd4cc3434U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.subscribed;
        values->insert(std::make_pair((int32_t)0x44aa8badU, slot));
    }
}

@end
