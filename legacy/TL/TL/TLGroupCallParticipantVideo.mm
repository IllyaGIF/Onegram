#import "TLGroupCallParticipantVideo.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLGroupCallParticipantVideo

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

@implementation TLGroupCallParticipantVideo$groupCallParticipantVideo

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x67753ac8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x6a9a1330U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLGroupCallParticipantVideo$groupCallParticipantVideo *instance = [[TLGroupCallParticipantVideo$groupCallParticipantVideo alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setEndpoint:metaObject->getString((int32_t)0x922f859dU)];
    [instance setSource_groups:metaObject->getArray((int32_t)0x2879eb6cU)];
    [instance setAudio_source:metaObject->getInt32((int32_t)0x17f01b6bU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.endpoint;
        values->insert(std::make_pair((int32_t)0x922f859dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.source_groups;
        values->insert(std::make_pair((int32_t)0x2879eb6cU, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.audio_source;
        values->insert(std::make_pair((int32_t)0x17f01b6bU, slot));
    }
}

@end
