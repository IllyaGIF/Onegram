#import "TLRPCchannels_toggleViewForumAsMessages.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputChannel.h"
#import "TLUpdates.h"

@implementation TLRPCchannels_toggleViewForumAsMessages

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

@implementation TLRPCchannels_toggleViewForumAsMessages$channels_toggleViewForumAsMessages

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9738bb15U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8f050f49U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCchannels_toggleViewForumAsMessages$channels_toggleViewForumAsMessages *instance = [[TLRPCchannels_toggleViewForumAsMessages$channels_toggleViewForumAsMessages alloc] init];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
    [instance setEnabled:metaObject->getBool((int32_t)0x335ec0eeU)];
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
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.enabled;
        values->insert(std::make_pair((int32_t)0x335ec0eeU, slot));
    }
}

@end
