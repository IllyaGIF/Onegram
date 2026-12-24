#import "TLRPCphone_getGroupCall.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputGroupCall.h"
#import "TLphone_GroupCall.h"

@implementation TLRPCphone_getGroupCall

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return (int)0x9e727aadU;
}

- (Class)responseClass
{
    return [TLphone_GroupCall class];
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

@implementation TLRPCphone_getGroupCall$phone_getGroupCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x41845dbU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xaf126e24U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_getGroupCall$phone_getGroupCall *instance = [[TLRPCphone_getGroupCall$phone_getGroupCall alloc] init];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
    [instance setLimit:metaObject->getInt32((int32_t)0xb8433fcaU)];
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
        slot.primitive.int32Value = self.limit;
        values->insert(std::make_pair((int32_t)0xb8433fcaU, slot));
    }
}

@end
