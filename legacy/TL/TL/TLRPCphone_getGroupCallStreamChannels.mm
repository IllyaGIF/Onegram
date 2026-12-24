#import "TLRPCphone_getGroupCallStreamChannels.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputGroupCall.h"
#import "TLphone_GroupCallStreamChannels.h"

@implementation TLRPCphone_getGroupCallStreamChannels

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return (int)0xd0e482b2U;
}

- (Class)responseClass
{
    return [TLphone_GroupCallStreamChannels class];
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

@implementation TLRPCphone_getGroupCallStreamChannels$phone_getGroupCallStreamChannels

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1ab21940U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2cb1a17cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_getGroupCallStreamChannels$phone_getGroupCallStreamChannels *instance = [[TLRPCphone_getGroupCallStreamChannels$phone_getGroupCallStreamChannels alloc] init];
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
