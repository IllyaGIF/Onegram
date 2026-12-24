#import "TLGroupCallParticipantVideoSourceGroup.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLGroupCallParticipantVideoSourceGroup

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

@implementation TLGroupCallParticipantVideoSourceGroup$groupCallParticipantVideoSourceGroup

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xdcb118b7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf4c6eb6U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLGroupCallParticipantVideoSourceGroup$groupCallParticipantVideoSourceGroup *instance = [[TLGroupCallParticipantVideoSourceGroup$groupCallParticipantVideoSourceGroup alloc] init];
    [instance setSemantics:metaObject->getString((int32_t)0xc3b04274U)];
    [instance setSources:metaObject->getArray((int32_t)0x7392958U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.semantics;
        values->insert(std::make_pair((int32_t)0xc3b04274U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.sources;
        values->insert(std::make_pair((int32_t)0x7392958U, slot));
    }
}

@end
