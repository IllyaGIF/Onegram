#import "TLRPCmessages_startBot.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLInputUser.h"
#import "TLUpdates.h"

@implementation TLRPCmessages_startBot

- (int)layerVersion
{
    return 41;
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

@implementation TLRPCmessages_startBot$messages_startBot

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe6df7378U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xabbcf900U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_startBot$messages_startBot *instance = [[TLRPCmessages_startBot$messages_startBot alloc] init];
    [instance setBot:metaObject->getObject((int32_t)0x5b476accU)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setRandom_id:metaObject->getInt64((int32_t)0xca5a160aU)];
    [instance setStart_param:metaObject->getString((int32_t)0x90d398cbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.bot;
        values->insert(std::make_pair((int32_t)0x5b476accU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.peer;
        values->insert(std::make_pair((int32_t)0x9344c37dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.random_id;
        values->insert(std::make_pair((int32_t)0xca5a160aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.start_param;
        values->insert(std::make_pair((int32_t)0x90d398cbU, slot));
    }
}

@end
