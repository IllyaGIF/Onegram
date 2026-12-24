#import "TLRPCphone_receivedCall.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPhoneCall.h"

@implementation TLRPCphone_receivedCall

- (int)layerVersion
{
    return 92;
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

@implementation TLRPCphone_receivedCall$phone_receivedCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x17d54f61U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x682804d9U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_receivedCall$phone_receivedCall *instance = [[TLRPCphone_receivedCall$phone_receivedCall alloc] init];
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
