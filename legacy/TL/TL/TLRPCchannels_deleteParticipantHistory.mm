#import "TLRPCchannels_deleteParticipantHistory.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputChannel.h"
#import "TLInputPeer.h"
#import "TLmessages_AffectedHistory.h"

@implementation TLRPCchannels_deleteParticipantHistory

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return (int)0xb45c69d1U;
}

- (Class)responseClass
{
    return [TLmessages_AffectedHistory class];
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

@implementation TLRPCchannels_deleteParticipantHistory$channels_deleteParticipantHistory

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x367544dbU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2b418fecU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCchannels_deleteParticipantHistory$channels_deleteParticipantHistory *instance = [[TLRPCchannels_deleteParticipantHistory$channels_deleteParticipantHistory alloc] init];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
    [instance setParticipant:metaObject->getObject((int32_t)0x837816d4U)];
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
        slot.nativeObject = self.participant;
        values->insert(std::make_pair((int32_t)0x837816d4U, slot));
    }
}

@end
