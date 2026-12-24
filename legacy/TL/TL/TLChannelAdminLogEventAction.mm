#import "TLChannelAdminLogEventAction.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLChatPhoto.h"
#import "TLMessage.h"
#import "TLChannelParticipant.h"
#import "TLInputStickerSet.h"

@implementation TLChannelAdminLogEventAction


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

@implementation TLChannelAdminLogEventAction$channelAdminLogEventActionChangeTitle

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe6dfb825U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5541bbdfU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelAdminLogEventAction$channelAdminLogEventActionChangeTitle *instance = [[TLChannelAdminLogEventAction$channelAdminLogEventActionChangeTitle alloc] init];
    [instance setPrev_value:metaObject->getString((int32_t)0x37014dc8U)];
    [instance setN_new_value:metaObject->getString((int32_t)0xc81df074U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.prev_value;
        values->insert(std::make_pair((int32_t)0x37014dc8U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.n_new_value;
        values->insert(std::make_pair((int32_t)0xc81df074U, slot));
    }
}

@end

@implementation TLChannelAdminLogEventAction$channelAdminLogEventActionChangeAbout

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x55188a2eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8465d5e7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelAdminLogEventAction$channelAdminLogEventActionChangeAbout *instance = [[TLChannelAdminLogEventAction$channelAdminLogEventActionChangeAbout alloc] init];
    [instance setPrev_value:metaObject->getString((int32_t)0x37014dc8U)];
    [instance setN_new_value:metaObject->getString((int32_t)0xc81df074U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.prev_value;
        values->insert(std::make_pair((int32_t)0x37014dc8U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.n_new_value;
        values->insert(std::make_pair((int32_t)0xc81df074U, slot));
    }
}

@end

@implementation TLChannelAdminLogEventAction$channelAdminLogEventActionChangeUsername

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6a4afc38U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2385ff1eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelAdminLogEventAction$channelAdminLogEventActionChangeUsername *instance = [[TLChannelAdminLogEventAction$channelAdminLogEventActionChangeUsername alloc] init];
    [instance setPrev_value:metaObject->getString((int32_t)0x37014dc8U)];
    [instance setN_new_value:metaObject->getString((int32_t)0xc81df074U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.prev_value;
        values->insert(std::make_pair((int32_t)0x37014dc8U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.n_new_value;
        values->insert(std::make_pair((int32_t)0xc81df074U, slot));
    }
}

@end

@implementation TLChannelAdminLogEventAction$channelAdminLogEventActionChangePhoto

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb82f55c3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xfe9e171dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelAdminLogEventAction$channelAdminLogEventActionChangePhoto *instance = [[TLChannelAdminLogEventAction$channelAdminLogEventActionChangePhoto alloc] init];
    [instance setPrev_photo:metaObject->getObject((int32_t)0xa5f14031U)];
    [instance setN_new_photo:metaObject->getObject((int32_t)0xe624d021U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.prev_photo;
        values->insert(std::make_pair((int32_t)0xa5f14031U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.n_new_photo;
        values->insert(std::make_pair((int32_t)0xe624d021U, slot));
    }
}

@end

@implementation TLChannelAdminLogEventAction$channelAdminLogEventActionToggleInvites

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1b7907aeU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x91acc9cbU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelAdminLogEventAction$channelAdminLogEventActionToggleInvites *instance = [[TLChannelAdminLogEventAction$channelAdminLogEventActionToggleInvites alloc] init];
    [instance setN_new_value:metaObject->getBool((int32_t)0xc81df074U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.n_new_value;
        values->insert(std::make_pair((int32_t)0xc81df074U, slot));
    }
}

@end

@implementation TLChannelAdminLogEventAction$channelAdminLogEventActionToggleSignatures

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x26ae0971U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5239264eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelAdminLogEventAction$channelAdminLogEventActionToggleSignatures *instance = [[TLChannelAdminLogEventAction$channelAdminLogEventActionToggleSignatures alloc] init];
    [instance setN_new_value:metaObject->getBool((int32_t)0xc81df074U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.n_new_value;
        values->insert(std::make_pair((int32_t)0xc81df074U, slot));
    }
}

@end

@implementation TLChannelAdminLogEventAction$channelAdminLogEventActionUpdatePinned

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe9e82c18U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa11d7a2eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelAdminLogEventAction$channelAdminLogEventActionUpdatePinned *instance = [[TLChannelAdminLogEventAction$channelAdminLogEventActionUpdatePinned alloc] init];
    [instance setMessage:metaObject->getObject((int32_t)0xc43b7853U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.message;
        values->insert(std::make_pair((int32_t)0xc43b7853U, slot));
    }
}

@end

@implementation TLChannelAdminLogEventAction$channelAdminLogEventActionEditMessage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x709b2405U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xaf0cfbc1U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelAdminLogEventAction$channelAdminLogEventActionEditMessage *instance = [[TLChannelAdminLogEventAction$channelAdminLogEventActionEditMessage alloc] init];
    [instance setPrev_message:metaObject->getObject((int32_t)0xbb325e90U)];
    [instance setN_new_message:metaObject->getObject((int32_t)0xea60186U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.prev_message;
        values->insert(std::make_pair((int32_t)0xbb325e90U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.n_new_message;
        values->insert(std::make_pair((int32_t)0xea60186U, slot));
    }
}

@end

@implementation TLChannelAdminLogEventAction$channelAdminLogEventActionDeleteMessage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x42e047bbU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xaf11ec2cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelAdminLogEventAction$channelAdminLogEventActionDeleteMessage *instance = [[TLChannelAdminLogEventAction$channelAdminLogEventActionDeleteMessage alloc] init];
    [instance setMessage:metaObject->getObject((int32_t)0xc43b7853U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.message;
        values->insert(std::make_pair((int32_t)0xc43b7853U, slot));
    }
}

@end

@implementation TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantJoin

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x183040d3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2e7c715eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantJoin *instance = [[TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantJoin alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantLeave

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf89777f2U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4bf24475U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantLeave *instance = [[TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantLeave alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantInvite

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe31c34d8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4a04b49aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantInvite *instance = [[TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantInvite alloc] init];
    [instance setParticipant:metaObject->getObject((int32_t)0x837816d4U)];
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
}

@end

@implementation TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantToggleBan

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe6d83d7eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x56d65dd5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantToggleBan *instance = [[TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantToggleBan alloc] init];
    [instance setPrev_participant:metaObject->getObject((int32_t)0x25d6d4b8U)];
    [instance setN_new_participant:metaObject->getObject((int32_t)0xf6311a80U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.prev_participant;
        values->insert(std::make_pair((int32_t)0x25d6d4b8U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.n_new_participant;
        values->insert(std::make_pair((int32_t)0xf6311a80U, slot));
    }
}

@end

@implementation TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantToggleAdmin

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd5676710U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc3c7a1b2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantToggleAdmin *instance = [[TLChannelAdminLogEventAction$channelAdminLogEventActionParticipantToggleAdmin alloc] init];
    [instance setPrev_participant:metaObject->getObject((int32_t)0x25d6d4b8U)];
    [instance setN_new_participant:metaObject->getObject((int32_t)0xf6311a80U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.prev_participant;
        values->insert(std::make_pair((int32_t)0x25d6d4b8U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.n_new_participant;
        values->insert(std::make_pair((int32_t)0xf6311a80U, slot));
    }
}

@end

@implementation TLChannelAdminLogEventAction$channelAdminLogEventActionChangeStickerSet

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb1c3caa7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf17e13b5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelAdminLogEventAction$channelAdminLogEventActionChangeStickerSet *instance = [[TLChannelAdminLogEventAction$channelAdminLogEventActionChangeStickerSet alloc] init];
    [instance setPrev_stickerset:metaObject->getObject((int32_t)0xa88400e1U)];
    [instance setN_new_stickerset:metaObject->getObject((int32_t)0xc2c4916cU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.prev_stickerset;
        values->insert(std::make_pair((int32_t)0xa88400e1U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.n_new_stickerset;
        values->insert(std::make_pair((int32_t)0xc2c4916cU, slot));
    }
}

@end

@implementation TLChannelAdminLogEventAction$channelAdminLogEventActionTogglePreHistoryHidden

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5f5c95f1U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x97d44287U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelAdminLogEventAction$channelAdminLogEventActionTogglePreHistoryHidden *instance = [[TLChannelAdminLogEventAction$channelAdminLogEventActionTogglePreHistoryHidden alloc] init];
    [instance setN_new_value:metaObject->getBool((int32_t)0xc81df074U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.n_new_value;
        values->insert(std::make_pair((int32_t)0xc81df074U, slot));
    }
}

@end
