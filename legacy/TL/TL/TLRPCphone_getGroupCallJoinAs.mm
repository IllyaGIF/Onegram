#import "TLRPCphone_getGroupCallJoinAs.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLphone_JoinAsPeers.h"

@implementation TLRPCphone_getGroupCallJoinAs

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return (int)0xafe5623fU;
}

- (Class)responseClass
{
    return [TLphone_JoinAsPeers class];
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

@implementation TLRPCphone_getGroupCallJoinAs$phone_getGroupCallJoinAs

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xef7c213aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9fc7153cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_getGroupCallJoinAs$phone_getGroupCallJoinAs *instance = [[TLRPCphone_getGroupCallJoinAs$phone_getGroupCallJoinAs alloc] init];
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
