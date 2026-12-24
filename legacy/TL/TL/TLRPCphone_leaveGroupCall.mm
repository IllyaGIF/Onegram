#import "TLRPCphone_leaveGroupCall.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputGroupCall.h"
#import "TLUpdates.h"

@implementation TLRPCphone_leaveGroupCall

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

@implementation TLRPCphone_leaveGroupCall$phone_leaveGroupCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x500377f9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd95fe108U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_leaveGroupCall$phone_leaveGroupCall *instance = [[TLRPCphone_leaveGroupCall$phone_leaveGroupCall alloc] init];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
    [instance setSource:metaObject->getInt32((int32_t)0xfa8e474aU)];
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
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.source;
        values->insert(std::make_pair((int32_t)0xfa8e474aU, slot));
    }
}

@end
