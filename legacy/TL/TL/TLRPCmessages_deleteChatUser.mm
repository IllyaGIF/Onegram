#import "TLRPCmessages_deleteChatUser.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputUser.h"
#import "TLUpdates.h"

@implementation TLRPCmessages_deleteChatUser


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

@implementation TLRPCmessages_deleteChatUser$messages_deleteChatUser

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe0611f16U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xcf0fceb9U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_deleteChatUser$messages_deleteChatUser *instance = [[TLRPCmessages_deleteChatUser$messages_deleteChatUser alloc] init];
    [instance setChat_id:metaObject->getInt64((int32_t)0x7234457cU)];
    [instance setUser_id:metaObject->getObject((int32_t)0xafdf4073U)];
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
}

@end

