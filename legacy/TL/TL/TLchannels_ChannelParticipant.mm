#import "TLchannels_ChannelParticipant.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLChannelParticipant.h"

@implementation TLchannels_ChannelParticipant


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

@implementation TLchannels_ChannelParticipant$channels_channelParticipant

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xdfb80317U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x77a1ed5bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLchannels_ChannelParticipant$channels_channelParticipant *instance = [[TLchannels_ChannelParticipant$channels_channelParticipant alloc] init];
    [instance setParticipant:metaObject->getObject((int32_t)0x837816d4U)];
    [instance setChats:metaObject->getArray((int32_t)0x4240ad02U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.participant;
        values->insert(std::make_pair((int32_t)0x837816d4U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.chats;
        values->insert(std::make_pair((int32_t)0x4240ad02U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end
