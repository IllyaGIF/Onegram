#import "TLChannelParticipantsFilter.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLChannelParticipantsFilter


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

@implementation TLChannelParticipantsFilter$channelParticipantsRecent

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xde3f3c79U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3299c20U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLChannelParticipantsFilter$channelParticipantsRecent *instance = [[TLChannelParticipantsFilter$channelParticipantsRecent alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLChannelParticipantsFilter$channelParticipantsAdmins

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb4608969U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x981d1035U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLChannelParticipantsFilter$channelParticipantsAdmins *instance = [[TLChannelParticipantsFilter$channelParticipantsAdmins alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLChannelParticipantsFilter$channelParticipantsBanned

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1427a5e1U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xeb80e009U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelParticipantsFilter$channelParticipantsBanned *instance = [[TLChannelParticipantsFilter$channelParticipantsBanned alloc] init];
    [instance setQ:metaObject->getString((int32_t)0xcd45cb1cU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.q;
        values->insert(std::make_pair((int32_t)0xcd45cb1cU, slot));
    }
}

@end

@implementation TLChannelParticipantsFilter$channelParticipantsSearch

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x656ac4bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc820ea99U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelParticipantsFilter$channelParticipantsSearch *instance = [[TLChannelParticipantsFilter$channelParticipantsSearch alloc] init];
    [instance setQ:metaObject->getString((int32_t)0xcd45cb1cU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.q;
        values->insert(std::make_pair((int32_t)0xcd45cb1cU, slot));
    }
}

@end

@implementation TLChannelParticipantsFilter$channelParticipantsKicked

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa3b54985U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb6bbfc3aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelParticipantsFilter$channelParticipantsKicked *instance = [[TLChannelParticipantsFilter$channelParticipantsKicked alloc] init];
    [instance setQ:metaObject->getString((int32_t)0xcd45cb1cU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.q;
        values->insert(std::make_pair((int32_t)0xcd45cb1cU, slot));
    }
}

@end
