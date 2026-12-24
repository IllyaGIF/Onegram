#import "TLPublicForward.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLMessage.h"
#import "TLPeer.h"

@implementation TLPublicForward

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

@implementation TLPublicForward$publicForwardMessage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1f2bf4aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2a0469b9U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPublicForward$publicForwardMessage *instance = [[TLPublicForward$publicForwardMessage alloc] init];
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

@implementation TLPublicForward$publicForwardStory

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xedf3add0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2bd32377U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPublicForward$publicForwardStory *instance = [[TLPublicForward$publicForwardStory alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setStory:metaObject->getObject((int32_t)0xd00cf6f4U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.peer;
        values->insert(std::make_pair((int32_t)0x9344c37dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.story;
        values->insert(std::make_pair((int32_t)0xd00cf6f4U, slot));
    }
}

@end
