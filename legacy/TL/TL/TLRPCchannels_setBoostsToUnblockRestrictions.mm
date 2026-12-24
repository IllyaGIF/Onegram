#import "TLRPCchannels_setBoostsToUnblockRestrictions.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputChannel.h"
#import "TLUpdates.h"

@implementation TLRPCchannels_setBoostsToUnblockRestrictions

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

@implementation TLRPCchannels_setBoostsToUnblockRestrictions$channels_setBoostsToUnblockRestrictions

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xad399ceeU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc1cfc7f2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCchannels_setBoostsToUnblockRestrictions$channels_setBoostsToUnblockRestrictions *instance = [[TLRPCchannels_setBoostsToUnblockRestrictions$channels_setBoostsToUnblockRestrictions alloc] init];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
    [instance setBoosts:metaObject->getInt32((int32_t)0x6969bc92U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.channel;
        values->insert(std::make_pair((int32_t)0xe11f3d41U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.boosts;
        values->insert(std::make_pair((int32_t)0x6969bc92U, slot));
    }
}

@end
