#import "TLRPCmessages_getFullChat.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLmessages_ChatFull.h"

@implementation TLRPCmessages_getFullChat

- (int)layerVersion
{
    return 8;
}

- (int)impliedResponseSignature
{
    return (int)0xe5d7d19cU;
}

- (Class)responseClass
{
    return [TLmessages_ChatFull class];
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

@implementation TLRPCmessages_getFullChat$messages_getFullChat

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xaeb00b34U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbb8f9fa6U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_getFullChat$messages_getFullChat *instance = [[TLRPCmessages_getFullChat$messages_getFullChat alloc] init];
    [instance setChat_id:metaObject->getInt64((int32_t)0x7234457cU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.chat_id;
        values->insert(std::make_pair((int32_t)0x7234457cU, slot));
    }
}

@end
