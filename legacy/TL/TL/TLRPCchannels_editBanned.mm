#import "TLRPCchannels_editBanned.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLChatBannedRights.h"
#import "TLInputChannel.h"
#import "TLInputPeer.h"
#import "TLUpdates.h"

@implementation TLRPCchannels_editBanned

- (int)layerVersion
{
    return 228;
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

@implementation TLRPCchannels_editBanned$channels_editBanned

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x96e6cd81U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x987e139aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCchannels_editBanned$channels_editBanned *instance = [[TLRPCchannels_editBanned$channels_editBanned alloc] init];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
    [instance setParticipant:metaObject->getObject((int32_t)0x837816d4U)];
    [instance setBanned_rights:metaObject->getObject((int32_t)0x7ecb6900U)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.banned_rights;
        values->insert(std::make_pair((int32_t)0x7ecb6900U, slot));
    }
}

@end
