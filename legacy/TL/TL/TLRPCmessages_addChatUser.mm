#import "TLRPCmessages_addChatUser.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputUser.h"
#import "TLUpdates.h"

@implementation TLRPCmessages_addChatUser


- (Class)responseClass
{
    return [TLUpdates class];
}

- (int)impliedResponseSignature
{
    return 0;
}

- (int)layerVersion
{
    return 26;
}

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

@implementation TLRPCmessages_addChatUser$messages_addChatUser

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf9a0aa09U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x83811712U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_addChatUser$messages_addChatUser *instance = [[TLRPCmessages_addChatUser$messages_addChatUser alloc] init];
    [instance setChat_id:metaObject->getInt64((int32_t)0x7234457cU)];
    [instance setUser_id:metaObject->getObject((int32_t)0xafdf4073U)];
    [instance setFwd_limit:metaObject->getInt32((int32_t)0x84177760U)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.fwd_limit;
        values->insert(std::make_pair((int32_t)0x84177760U, slot));
    }
}

@end

