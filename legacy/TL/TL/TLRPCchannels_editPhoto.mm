#import "TLRPCchannels_editPhoto.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputChannel.h"
#import "TLInputChatPhoto.h"
#import "TLUpdates.h"

@implementation TLRPCchannels_editPhoto

- (int)layerVersion
{
    return 38;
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

@implementation TLRPCchannels_editPhoto$channels_editPhoto

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf12e57c9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x260eb5e4U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCchannels_editPhoto$channels_editPhoto *instance = [[TLRPCchannels_editPhoto$channels_editPhoto alloc] init];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
    [instance setPhoto:metaObject->getObject((int32_t)0xe6c52372U)];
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
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.photo;
        values->insert(std::make_pair((int32_t)0xe6c52372U, slot));
    }
}

@end
