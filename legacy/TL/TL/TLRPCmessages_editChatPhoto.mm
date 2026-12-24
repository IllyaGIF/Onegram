#import "TLRPCmessages_editChatPhoto.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputChatPhoto.h"
#import "TLUpdates.h"

@implementation TLRPCmessages_editChatPhoto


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

@implementation TLRPCmessages_editChatPhoto$messages_editChatPhoto

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xca4c79d8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x829bb82fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_editChatPhoto$messages_editChatPhoto *instance = [[TLRPCmessages_editChatPhoto$messages_editChatPhoto alloc] init];
    [instance setChat_id:metaObject->getInt64((int32_t)0x7234457cU)];
    [instance setPhoto:metaObject->getObject((int32_t)0xe6c52372U)];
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
        slot.nativeObject = self.photo;
        values->insert(std::make_pair((int32_t)0xe6c52372U, slot));
    }
}

@end

