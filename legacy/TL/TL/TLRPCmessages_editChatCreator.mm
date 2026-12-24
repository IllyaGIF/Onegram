#import "TLRPCmessages_editChatCreator.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputCheckPasswordSRP.h"
#import "TLInputPeer.h"
#import "TLInputUser.h"
#import "TLUpdates.h"

@implementation TLRPCmessages_editChatCreator

- (int)layerVersion
{
    return 233;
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

@implementation TLRPCmessages_editChatCreator$messages_editChatCreator

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf743b857U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf6bda63fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_editChatCreator$messages_editChatCreator *instance = [[TLRPCmessages_editChatCreator$messages_editChatCreator alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setUser_id:metaObject->getObject((int32_t)0xafdf4073U)];
    [instance setPassword:metaObject->getObject((int32_t)0x5aa034f2U)];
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
        slot.nativeObject = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.password;
        values->insert(std::make_pair((int32_t)0x5aa034f2U, slot));
    }
}

@end
