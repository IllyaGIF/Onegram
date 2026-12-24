#import "TLRPCmessages_receivedQueue.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCmessages_receivedQueue

- (int)layerVersion
{
    return 8;
}

- (int)impliedResponseSignature
{
    return (int)0xc734a64eU;
}

- (Class)responseClass
{
    return [NSArray class];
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

@implementation TLRPCmessages_receivedQueue$messages_receivedQueue

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x55a5bb66U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x790f5df6U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_receivedQueue$messages_receivedQueue *instance = [[TLRPCmessages_receivedQueue$messages_receivedQueue alloc] init];
    [instance setMax_qts:metaObject->getInt32((int32_t)0xcea6acceU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.max_qts;
        values->insert(std::make_pair((int32_t)0xcea6acceU, slot));
    }
}

@end
