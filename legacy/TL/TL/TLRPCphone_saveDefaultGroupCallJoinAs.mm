#import "TLRPCphone_saveDefaultGroupCallJoinAs.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"

@implementation TLRPCphone_saveDefaultGroupCallJoinAs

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

@implementation TLRPCphone_saveDefaultGroupCallJoinAs$phone_saveDefaultGroupCallJoinAs

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x575e1f8cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x53ca7011U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_saveDefaultGroupCallJoinAs$phone_saveDefaultGroupCallJoinAs *instance = [[TLRPCphone_saveDefaultGroupCallJoinAs$phone_saveDefaultGroupCallJoinAs alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setJoin_as:metaObject->getObject((int32_t)0x2429d41cU)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.join_as;
        values->insert(std::make_pair((int32_t)0x2429d41cU, slot));
    }
}

@end
