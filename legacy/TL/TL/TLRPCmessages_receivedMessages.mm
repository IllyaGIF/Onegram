#import "TLRPCmessages_receivedMessages.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCmessages_receivedMessages

- (int)layerVersion
{
    return 28;
}

- (int)impliedResponseSignature
{
    return (int)0xa76738edU;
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

@implementation TLRPCmessages_receivedMessages$messages_receivedMessages

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5a954c0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2a5097f5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_receivedMessages$messages_receivedMessages *instance = [[TLRPCmessages_receivedMessages$messages_receivedMessages alloc] init];
    [instance setMax_id:metaObject->getInt32((int32_t)0xe2c00aceU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.max_id;
        values->insert(std::make_pair((int32_t)0xe2c00aceU, slot));
    }
}

@end
