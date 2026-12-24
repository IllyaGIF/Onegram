#import "TLchannels_ChannelParticipants.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLchannels_ChannelParticipants


- (int32_t)TLconstructorSignature
{
    return 0;
}

- (int32_t)TLconstructorName
{
    return 0;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}


@end

@implementation TLchannels_ChannelParticipants$channels_channelParticipants

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf56ee2a8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb17cd3d8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLchannels_ChannelParticipants$channels_channelParticipants *instance = [[TLchannels_ChannelParticipants$channels_channelParticipants alloc] init];
    [instance setCount:metaObject->getInt32((int32_t)0x5fa6aa74U)];
    [instance setParticipants:metaObject->getArray((int32_t)0xe0e25c28U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.count;
        values->insert(std::make_pair((int32_t)0x5fa6aa74U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.participants;
        values->insert(std::make_pair((int32_t)0xe0e25c28U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end

@implementation TLchannels_ChannelParticipants$channels_channelParticipantsNotModified

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf0173fe9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xdf763428U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLchannels_ChannelParticipants$channels_channelParticipantsNotModified *instance = [[TLchannels_ChannelParticipants$channels_channelParticipantsNotModified alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
