#import "TLRPCmessages_deleteTopicHistory.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLmessages_AffectedHistory.h"

@implementation TLRPCmessages_deleteTopicHistory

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

@implementation TLRPCmessages_deleteTopicHistory$messages_deleteTopicHistory

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd2816f10U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8ba00410U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_deleteTopicHistory$messages_deleteTopicHistory *instance = [[TLRPCmessages_deleteTopicHistory$messages_deleteTopicHistory alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setTop_msg_id:metaObject->getInt32((int32_t)0xa751959U)];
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
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.top_msg_id;
        values->insert(std::make_pair((int32_t)0xa751959U, slot));
    }
}

@end
