#import "TLRPCchannels_updateEmojiStatus.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLEmojiStatus.h"
#import "TLInputChannel.h"
#import "TLUpdates.h"

@implementation TLRPCchannels_updateEmojiStatus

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

@implementation TLRPCchannels_updateEmojiStatus$channels_updateEmojiStatus

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf0d3e6a8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5cd99c90U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCchannels_updateEmojiStatus$channels_updateEmojiStatus *instance = [[TLRPCchannels_updateEmojiStatus$channels_updateEmojiStatus alloc] init];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
    [instance setEmoji_status:metaObject->getObject((int32_t)0xc16170b2U)];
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
        slot.nativeObject = self.emoji_status;
        values->insert(std::make_pair((int32_t)0xc16170b2U, slot));
    }
}

@end
