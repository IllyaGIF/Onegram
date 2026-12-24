#import "TLRPCphone_checkGroupCall.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputGroupCall.h"

@implementation TLRPCphone_checkGroupCall

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return (int)0xa03855ae;
}

- (Class)responseClass
{
    return [NSArray class];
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

@implementation TLRPCphone_checkGroupCall$phone_checkGroupCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb59cf977U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe76fde85U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_checkGroupCall$phone_checkGroupCall *instance = [[TLRPCphone_checkGroupCall$phone_checkGroupCall alloc] init];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
    [instance setSources:metaObject->getArray((int32_t)0x7392958U)];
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
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.sources;
        values->insert(std::make_pair((int32_t)0x7392958U, slot));
    }
}

@end
