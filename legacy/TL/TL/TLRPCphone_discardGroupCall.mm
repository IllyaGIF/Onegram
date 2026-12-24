#import "TLRPCphone_discardGroupCall.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputGroupCall.h"
#import "TLUpdates.h"

@implementation TLRPCphone_discardGroupCall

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

@implementation TLRPCphone_discardGroupCall$phone_discardGroupCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7a777135U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x88d6f4U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_discardGroupCall$phone_discardGroupCall *instance = [[TLRPCphone_discardGroupCall$phone_discardGroupCall alloc] init];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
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
}

@end
