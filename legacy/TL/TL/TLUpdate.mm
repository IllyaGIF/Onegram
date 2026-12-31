#import "TLUpdate.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLChatParticipants.h"
#import "TLUserStatus.h"
#import "TLPhoneCall.h"
#import "TLPhoneConnection.h"
#import "TLUserProfilePhoto.h"
#import "TLEncryptedMessage.h"
#import "TLEncryptedChat.h"
#import "TLNotifyPeer.h"
#import "TLPeerNotifySettings.h"
#import "TLSendMessageAction.h"
#import "TLPrivacyKey.h"
#import "TLMessage.h"
#import "TLPeer.h"
#import "TLContactLink.h"
#import "TLWebPage.h"
#import "TLMessageGroup.h"
#import "TLmessages_StickerSet.h"
#import "TLDraftMessage.h"
#import "TLMessageMedia.h"
#import "TLLangPackDifference.h"
#import "TLLangPackLanguage.h"
#import "TLGroupCall.h"
#import "TLInputGroupCall.h"
#import "TLDataJSON.h"
#import "TLWalletState.h"

@implementation TLUpdate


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

@implementation TLUpdate$updateMessageID

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4e90bfd6U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xfbcd22b5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateMessageID *instance = [[TLUpdate$updateMessageID alloc] init];
    [instance setN_id:metaObject->getInt32((int32_t)0x7a5601fbU)];
    [instance setRandom_id:metaObject->getInt64((int32_t)0xca5a160aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.random_id;
        values->insert(std::make_pair((int32_t)0xca5a160aU, slot));
    }
}

@end

@implementation TLUpdate$updateRestoreMessages

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd15de04dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8c21e474U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateRestoreMessages *instance = [[TLUpdate$updateRestoreMessages alloc] init];
    [instance setMessages:metaObject->getArray((int32_t)0x8c97b94fU)];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.messages;
        values->insert(std::make_pair((int32_t)0x8c97b94fU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
}

@end

@implementation TLUpdate$updateChatParticipants

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7761198U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xcc141a77U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateChatParticipants *instance = [[TLUpdate$updateChatParticipants alloc] init];
    [instance setParticipants:metaObject->getObject((int32_t)0xe0e25c28U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.participants;
        values->insert(std::make_pair((int32_t)0xe0e25c28U, slot));
    }
}

@end

@implementation TLUpdate$updateUserStatus

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1bfbd823U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x48b263c8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateUserStatus *instance = [[TLUpdate$updateUserStatus alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setStatus:metaObject->getObject((int32_t)0xab757700U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.status;
        values->insert(std::make_pair((int32_t)0xab757700U, slot));
    }
}

@end

@implementation TLUpdate$updateContactRegistered

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2575bbb9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa8b24c75U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateContactRegistered *instance = [[TLUpdate$updateContactRegistered alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
}

@end

@implementation TLUpdate$updateContactLocated

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5f83b963U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x35d0d4f0U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateContactLocated *instance = [[TLUpdate$updateContactLocated alloc] init];
    [instance setContacts:metaObject->getArray((int32_t)0x48dc7107U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.contacts;
        values->insert(std::make_pair((int32_t)0x48dc7107U, slot));
    }
}

@end

@implementation TLUpdate$updateActivation

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6f690963U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1b92ff80U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateActivation *instance = [[TLUpdate$updateActivation alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
}

@end

@implementation TLUpdate$updatePhoneCallRequested

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xdad7490eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd2a99b80U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updatePhoneCallRequested *instance = [[TLUpdate$updatePhoneCallRequested alloc] init];
    [instance setPhone_call:metaObject->getObject((int32_t)0x77bcd691U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.phone_call;
        values->insert(std::make_pair((int32_t)0x77bcd691U, slot));
    }
}

@end

@implementation TLUpdate$updatePhoneCallConfirmed

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5609ff88U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x65fc818bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updatePhoneCallConfirmed *instance = [[TLUpdate$updatePhoneCallConfirmed alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setA_or_b:metaObject->getBytes((int32_t)0xd2c3dff4U)];
    [instance setConnection:metaObject->getObject((int32_t)0xb5b12f84U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.a_or_b;
        values->insert(std::make_pair((int32_t)0xd2c3dff4U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.connection;
        values->insert(std::make_pair((int32_t)0xb5b12f84U, slot));
    }
}

@end

@implementation TLUpdate$updatePhoneCallDeclined

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x31ae2cc2U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd99045cbU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updatePhoneCallDeclined *instance = [[TLUpdate$updatePhoneCallDeclined alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end

@implementation TLUpdate$updateUserPhoto

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x95313b0cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x88f33ef8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateUserPhoto *instance = [[TLUpdate$updateUserPhoto alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setPhoto:metaObject->getObject((int32_t)0xe6c52372U)];
    [instance setPrevious:metaObject->getBool((int32_t)0x34505af2U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.photo;
        values->insert(std::make_pair((int32_t)0xe6c52372U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.previous;
        values->insert(std::make_pair((int32_t)0x34505af2U, slot));
    }
}

@end

@implementation TLUpdate$updateNewEncryptedMessage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x12bcbd9aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8cfe55d7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateNewEncryptedMessage *instance = [[TLUpdate$updateNewEncryptedMessage alloc] init];
    [instance setMessage:metaObject->getObject((int32_t)0xc43b7853U)];
    [instance setQts:metaObject->getInt32((int32_t)0x3c528e55U)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.qts;
        values->insert(std::make_pair((int32_t)0x3c528e55U, slot));
    }
}

@end

@implementation TLUpdate$updateEncryptedChatTyping

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1710f156U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xaeaf448fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateEncryptedChatTyping *instance = [[TLUpdate$updateEncryptedChatTyping alloc] init];
    [instance setChat_id:metaObject->getInt32((int32_t)0x7234457cU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.chat_id;
        values->insert(std::make_pair((int32_t)0x7234457cU, slot));
    }
}

@end

@implementation TLUpdate$updateEncryption

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb4a2e88dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4f822e35U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateEncryption *instance = [[TLUpdate$updateEncryption alloc] init];
    [instance setChat:metaObject->getObject((int32_t)0xa8950b16U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.chat;
        values->insert(std::make_pair((int32_t)0xa8950b16U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
}

@end

@implementation TLUpdate$updateEncryptedMessagesRead

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x38fe25b7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb8e3d3c4U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateEncryptedMessagesRead *instance = [[TLUpdate$updateEncryptedMessagesRead alloc] init];
    [instance setChat_id:metaObject->getInt32((int32_t)0x7234457cU)];
    [instance setMax_date:metaObject->getInt32((int32_t)0xf4d47b51U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.chat_id;
        values->insert(std::make_pair((int32_t)0x7234457cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.max_date;
        values->insert(std::make_pair((int32_t)0xf4d47b51U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
}

@end

@implementation TLUpdate$updateChatParticipantDelete

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6e5f8c22U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7fec1b13U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateChatParticipantDelete *instance = [[TLUpdate$updateChatParticipantDelete alloc] init];
    [instance setChat_id:metaObject->getInt64((int32_t)0x7234457cU)];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setVersion:metaObject->getInt32((int32_t)0x4ea810e9U)];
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
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.version;
        values->insert(std::make_pair((int32_t)0x4ea810e9U, slot));
    }
}

@end

@implementation TLUpdate$updateDcOptions

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8e5e9873U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xfba8237eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateDcOptions *instance = [[TLUpdate$updateDcOptions alloc] init];
    [instance setDc_options:metaObject->getArray((int32_t)0x25e6c768U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.dc_options;
        values->insert(std::make_pair((int32_t)0x25e6c768U, slot));
    }
}

@end

@implementation TLUpdate$updateUserBlocked

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x80ece81aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7e1f1857U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateUserBlocked *instance = [[TLUpdate$updateUserBlocked alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setBlocked:metaObject->getBool((int32_t)0xb651736fU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.blocked;
        values->insert(std::make_pair((int32_t)0xb651736fU, slot));
    }
}

@end

@implementation TLUpdate$updateNotifySettings

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xbec268efU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa51d20b5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateNotifySettings *instance = [[TLUpdate$updateNotifySettings alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setNotify_settings:metaObject->getObject((int32_t)0xfa59265U)];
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
        slot.nativeObject = self.notify_settings;
        values->insert(std::make_pair((int32_t)0xfa59265U, slot));
    }
}

@end

@implementation TLUpdate$updateUserTyping

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5c486927U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x83cd7672U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateUserTyping *instance = [[TLUpdate$updateUserTyping alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setAction:metaObject->getObject((int32_t)0xc2d4a0f7U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.action;
        values->insert(std::make_pair((int32_t)0xc2d4a0f7U, slot));
    }
}

@end

@implementation TLUpdate$updateChatUserTyping

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9a65ea1fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xecc51515U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateChatUserTyping *instance = [[TLUpdate$updateChatUserTyping alloc] init];
    [instance setChat_id:metaObject->getInt64((int32_t)0x7234457cU)];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setAction:metaObject->getObject((int32_t)0xc2d4a0f7U)];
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
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.action;
        values->insert(std::make_pair((int32_t)0xc2d4a0f7U, slot));
    }
}

@end

@implementation TLUpdate$updateUserName

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa7332b73U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe13ece0U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateUserName *instance = [[TLUpdate$updateUserName alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setFirst_name:metaObject->getString((int32_t)0xa604f05dU)];
    [instance setLast_name:metaObject->getString((int32_t)0x10662e0eU)];
    [instance setUsername:metaObject->getString((int32_t)0x626830caU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.first_name;
        values->insert(std::make_pair((int32_t)0xa604f05dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.last_name;
        values->insert(std::make_pair((int32_t)0x10662e0eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.username;
        values->insert(std::make_pair((int32_t)0x626830caU, slot));
    }
}

@end

@implementation TLUpdate$updatePrivacy

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xee3b272aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x80d0afbdU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updatePrivacy *instance = [[TLUpdate$updatePrivacy alloc] init];
    [instance setKey:metaObject->getObject((int32_t)0x6d6f838dU)];
    [instance setRules:metaObject->getArray((int32_t)0x2aa6ccaU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.key;
        values->insert(std::make_pair((int32_t)0x6d6f838dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.rules;
        values->insert(std::make_pair((int32_t)0x2aa6ccaU, slot));
    }
}

@end

@implementation TLUpdate$updateUserPhone

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x12b9417bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf4e1bdf6U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateUserPhone *instance = [[TLUpdate$updateUserPhone alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setPhone:metaObject->getString((int32_t)0x9e6a8d86U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.phone;
        values->insert(std::make_pair((int32_t)0x9e6a8d86U, slot));
    }
}

@end

@implementation TLUpdate$updateNewMessage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1f2b0afdU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1238c8f8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateNewMessage *instance = [[TLUpdate$updateNewMessage alloc] init];
    [instance setMessage:metaObject->getObject((int32_t)0xc43b7853U)];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    [instance setPts_count:metaObject->getInt32((int32_t)0x4ad9fe06U)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts_count;
        values->insert(std::make_pair((int32_t)0x4ad9fe06U, slot));
    }
}

@end

@implementation TLUpdate$updateDeleteMessages

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa20db0e5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5e1b624eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateDeleteMessages *instance = [[TLUpdate$updateDeleteMessages alloc] init];
    [instance setMessages:metaObject->getArray((int32_t)0x8c97b94fU)];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    [instance setPts_count:metaObject->getInt32((int32_t)0x4ad9fe06U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.messages;
        values->insert(std::make_pair((int32_t)0x8c97b94fU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts_count;
        values->insert(std::make_pair((int32_t)0x4ad9fe06U, slot));
    }
}

@end

@implementation TLUpdate$updateReadHistoryInbox

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9961fd5cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x35d81163U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateReadHistoryInbox *instance = [[TLUpdate$updateReadHistoryInbox alloc] init];
    [instance setStill_unread_count:-1];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setMax_id:metaObject->getInt32((int32_t)0xe2c00aceU)];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    [instance setPts_count:metaObject->getInt32((int32_t)0x4ad9fe06U)];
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
        slot.primitive.int32Value = self.max_id;
        values->insert(std::make_pair((int32_t)0xe2c00aceU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts_count;
        values->insert(std::make_pair((int32_t)0x4ad9fe06U, slot));
    }
}

@end

@implementation TLUpdate$updateReadHistoryOutbox

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2f2f21bfU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1b325cd6U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateReadHistoryOutbox *instance = [[TLUpdate$updateReadHistoryOutbox alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setMax_id:metaObject->getInt32((int32_t)0xe2c00aceU)];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    [instance setPts_count:metaObject->getInt32((int32_t)0x4ad9fe06U)];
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
        slot.primitive.int32Value = self.max_id;
        values->insert(std::make_pair((int32_t)0xe2c00aceU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts_count;
        values->insert(std::make_pair((int32_t)0x4ad9fe06U, slot));
    }
}

@end

@implementation TLUpdate$updatePinnedMessagesModern
@end

@implementation TLUpdate$updatePinnedChannelMessagesModern
@end

@implementation TLUpdate$updateContactLink

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9d2e67c5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x78cd1dc2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateContactLink *instance = [[TLUpdate$updateContactLink alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setMy_link:metaObject->getObject((int32_t)0xc9f9705aU)];
    [instance setForeign_link:metaObject->getObject((int32_t)0x1c49ffafU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.my_link;
        values->insert(std::make_pair((int32_t)0xc9f9705aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.foreign_link;
        values->insert(std::make_pair((int32_t)0x1c49ffafU, slot));
    }
}

@end

@implementation TLUpdate$updateReadMessagesContents

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x68c13933U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbff26a94U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateReadMessagesContents *instance = [[TLUpdate$updateReadMessagesContents alloc] init];
    [instance setMessages:metaObject->getArray((int32_t)0x8c97b94fU)];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    [instance setPts_count:metaObject->getInt32((int32_t)0x4ad9fe06U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.messages;
        values->insert(std::make_pair((int32_t)0x8c97b94fU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts_count;
        values->insert(std::make_pair((int32_t)0x4ad9fe06U, slot));
    }
}

@end

@implementation TLUpdate$updateChatParticipantAdd

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xea4b0e5cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x73f323cdU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateChatParticipantAdd *instance = [[TLUpdate$updateChatParticipantAdd alloc] init];
    [instance setChat_id:metaObject->getInt64((int32_t)0x7234457cU)];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setInviter_id:metaObject->getInt64((int32_t)0x9ddfbd93U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setVersion:metaObject->getInt32((int32_t)0x4ea810e9U)];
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
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.inviter_id;
        values->insert(std::make_pair((int32_t)0x9ddfbd93U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.version;
        values->insert(std::make_pair((int32_t)0x4ea810e9U, slot));
    }
}

@end

@implementation TLUpdate$updateWebPage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7f891213U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xcb53d8faU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateWebPage *instance = [[TLUpdate$updateWebPage alloc] init];
    [instance setWebpage:metaObject->getObject((int32_t)0x9ae475f8U)];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    [instance setPts_count:metaObject->getInt32((int32_t)0x4ad9fe06U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.webpage;
        values->insert(std::make_pair((int32_t)0x9ae475f8U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts_count;
        values->insert(std::make_pair((int32_t)0x4ad9fe06U, slot));
    }
}

@end

@implementation TLUpdate$updateChannel

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb6d45656U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc6b3ac6eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateChannel *instance = [[TLUpdate$updateChannel alloc] init];
    [instance setChannel_id:metaObject->getInt64((int32_t)0x1cfcdb86U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.channel_id;
        values->insert(std::make_pair((int32_t)0x1cfcdb86U, slot));
    }
}

@end

@implementation TLUpdate$updateChannelGroup

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc36c1e3cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x85296c06U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateChannelGroup *instance = [[TLUpdate$updateChannelGroup alloc] init];
    [instance setChannel_id:metaObject->getInt64((int32_t)0x1cfcdb86U)];
    [instance setGroup:metaObject->getObject((int32_t)0x5a6e0b4U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.channel_id;
        values->insert(std::make_pair((int32_t)0x1cfcdb86U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.group;
        values->insert(std::make_pair((int32_t)0x5a6e0b4U, slot));
    }
}

@end

@implementation TLUpdate$updateNewChannelMessage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x62ba04d9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x42a922c5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateNewChannelMessage *instance = [[TLUpdate$updateNewChannelMessage alloc] init];
    [instance setMessage:metaObject->getObject((int32_t)0xc43b7853U)];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    [instance setPts_count:metaObject->getInt32((int32_t)0x4ad9fe06U)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts_count;
        values->insert(std::make_pair((int32_t)0x4ad9fe06U, slot));
    }
}

@end

@implementation TLUpdate$updateReadChannelInbox

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4214f37fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc0325936U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateReadChannelInbox *instance = [[TLUpdate$updateReadChannelInbox alloc] init];
    [instance setStill_unread_count:-1];
    [instance setChannel_id:metaObject->getInt64((int32_t)0x1cfcdb86U)];
    [instance setMax_id:metaObject->getInt32((int32_t)0xe2c00aceU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.channel_id;
        values->insert(std::make_pair((int32_t)0x1cfcdb86U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.max_id;
        values->insert(std::make_pair((int32_t)0xe2c00aceU, slot));
    }
}

@end

@implementation TLUpdate$updateDeleteChannelMessages

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc37521c9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x214271f3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateDeleteChannelMessages *instance = [[TLUpdate$updateDeleteChannelMessages alloc] init];
    [instance setChannel_id:metaObject->getInt64((int32_t)0x1cfcdb86U)];
    [instance setMessages:metaObject->getArray((int32_t)0x8c97b94fU)];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    [instance setPts_count:metaObject->getInt32((int32_t)0x4ad9fe06U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.channel_id;
        values->insert(std::make_pair((int32_t)0x1cfcdb86U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.messages;
        values->insert(std::make_pair((int32_t)0x8c97b94fU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts_count;
        values->insert(std::make_pair((int32_t)0x4ad9fe06U, slot));
    }
}

@end

@implementation TLUpdate$updateChannelMessageViews

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x98a12b4bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xfac722e9U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateChannelMessageViews *instance = [[TLUpdate$updateChannelMessageViews alloc] init];
    [instance setChannel_id:metaObject->getInt64((int32_t)0x1cfcdb86U)];
    [instance setN_id:metaObject->getInt32((int32_t)0x7a5601fbU)];
    [instance setViews:metaObject->getInt32((int32_t)0xe59deddfU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.channel_id;
        values->insert(std::make_pair((int32_t)0x1cfcdb86U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.views;
        values->insert(std::make_pair((int32_t)0xe59deddfU, slot));
    }
}

@end

@implementation TLUpdate$updateChatAdmins

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6e947941U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7b09fcdfU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateChatAdmins *instance = [[TLUpdate$updateChatAdmins alloc] init];
    [instance setChat_id:metaObject->getInt64((int32_t)0x7234457cU)];
    [instance setEnabled:metaObject->getBool((int32_t)0x335ec0eeU)];
    [instance setVersion:metaObject->getInt32((int32_t)0x4ea810e9U)];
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
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.enabled;
        values->insert(std::make_pair((int32_t)0x335ec0eeU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.version;
        values->insert(std::make_pair((int32_t)0x4ea810e9U, slot));
    }
}

@end

@implementation TLUpdate$updateChatParticipantAdmin

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb6901959U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb0816061U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateChatParticipantAdmin *instance = [[TLUpdate$updateChatParticipantAdmin alloc] init];
    [instance setChat_id:metaObject->getInt64((int32_t)0x7234457cU)];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setIs_admin:metaObject->getBool((int32_t)0x41fdf05aU)];
    [instance setVersion:metaObject->getInt32((int32_t)0x4ea810e9U)];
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
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.is_admin;
        values->insert(std::make_pair((int32_t)0x41fdf05aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.version;
        values->insert(std::make_pair((int32_t)0x4ea810e9U, slot));
    }
}

@end

@implementation TLUpdate$updateNewStickerSet

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x688a30aaU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9e624634U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateNewStickerSet *instance = [[TLUpdate$updateNewStickerSet alloc] init];
    [instance setStickerset:metaObject->getObject((int32_t)0xaac37694U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.stickerset;
        values->insert(std::make_pair((int32_t)0xaac37694U, slot));
    }
}

@end

@implementation TLUpdate$updateStickerSets

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x43ae3decU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe8fbc566U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLUpdate$updateStickerSets *instance = [[TLUpdate$updateStickerSets alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLUpdate$updateSavedGifs

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9375341eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3beee132U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLUpdate$updateSavedGifs *instance = [[TLUpdate$updateSavedGifs alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLUpdate$updateEditChannelMessage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1b3f4df7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x17ac2ddbU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateEditChannelMessage *instance = [[TLUpdate$updateEditChannelMessage alloc] init];
    [instance setMessage:metaObject->getObject((int32_t)0xc43b7853U)];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    [instance setPts_count:metaObject->getInt32((int32_t)0x4ad9fe06U)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts_count;
        values->insert(std::make_pair((int32_t)0x4ad9fe06U, slot));
    }
}

@end

@implementation TLUpdate$updateChannelPinnedMessage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x98592475U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd7cb3038U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateChannelPinnedMessage *instance = [[TLUpdate$updateChannelPinnedMessage alloc] init];
    [instance setChannel_id:metaObject->getInt64((int32_t)0x1cfcdb86U)];
    [instance setN_id:metaObject->getInt32((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.channel_id;
        values->insert(std::make_pair((int32_t)0x1cfcdb86U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end

@implementation TLUpdate$updateChannelTooLongMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe17a8feU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb06c83f8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLUpdate$updateChannelTooLongMeta *instance = [[TLUpdate$updateChannelTooLongMeta alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLUpdate$updateEditMessage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe40370a3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xab25af7bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateEditMessage *instance = [[TLUpdate$updateEditMessage alloc] init];
    [instance setMessage:metaObject->getObject((int32_t)0xc43b7853U)];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    [instance setPts_count:metaObject->getInt32((int32_t)0x4ad9fe06U)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts_count;
        values->insert(std::make_pair((int32_t)0x4ad9fe06U, slot));
    }
}

@end

@implementation TLUpdate$updateReadChannelOutbox

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x25d6c9c7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb082cf0fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateReadChannelOutbox *instance = [[TLUpdate$updateReadChannelOutbox alloc] init];
    [instance setChannel_id:metaObject->getInt64((int32_t)0x1cfcdb86U)];
    [instance setMax_id:metaObject->getInt32((int32_t)0xe2c00aceU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.channel_id;
        values->insert(std::make_pair((int32_t)0x1cfcdb86U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.max_id;
        values->insert(std::make_pair((int32_t)0xe2c00aceU, slot));
    }
}

@end

@implementation TLUpdate$updateDraftMessage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xee2bb969U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xfe7220e2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateDraftMessage *instance = [[TLUpdate$updateDraftMessage alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setDraft:metaObject->getObject((int32_t)0x67a43482U)];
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
        slot.nativeObject = self.draft;
        values->insert(std::make_pair((int32_t)0x67a43482U, slot));
    }
}

@end

@implementation TLUpdate$updateReadFeaturedStickers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x571d2742U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x6e017378U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLUpdate$updateReadFeaturedStickers *instance = [[TLUpdate$updateReadFeaturedStickers alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLUpdate$updateRecentStickers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9a422c20U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x15cdf58U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLUpdate$updateRecentStickers *instance = [[TLUpdate$updateRecentStickers alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLUpdate$updateConfig

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa229dd06U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x547799f3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLUpdate$updateConfig *instance = [[TLUpdate$updateConfig alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLUpdate$updatePtsChanged

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3354678fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xdb1205e2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLUpdate$updatePtsChanged *instance = [[TLUpdate$updatePtsChanged alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLUpdate$updateStickerSetsOrder

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xbb2d201U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x36f35b1aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateStickerSetsOrder *instance = [[TLUpdate$updateStickerSetsOrder alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setOrder:metaObject->getArray((int32_t)0x40fe6817U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.order;
        values->insert(std::make_pair((int32_t)0x40fe6817U, slot));
    }
}

@end

@implementation TLUpdate$updateChannelWebPage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x40771900U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x715d66adU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateChannelWebPage *instance = [[TLUpdate$updateChannelWebPage alloc] init];
    [instance setChannel_id:metaObject->getInt64((int32_t)0x1cfcdb86U)];
    [instance setWebpage:metaObject->getObject((int32_t)0x9ae475f8U)];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    [instance setPts_count:metaObject->getInt32((int32_t)0x4ad9fe06U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.channel_id;
        values->insert(std::make_pair((int32_t)0x1cfcdb86U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.webpage;
        values->insert(std::make_pair((int32_t)0x9ae475f8U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts_count;
        values->insert(std::make_pair((int32_t)0x4ad9fe06U, slot));
    }
}

@end

@implementation TLUpdate$updateServiceNotificationMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x15b5ccd3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4dc70db6U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateServiceNotificationMeta *instance = [[TLUpdate$updateServiceNotificationMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setInbox_date:metaObject->getInt32((int32_t)0xb15d3094U)];
    [instance setType:metaObject->getString((int32_t)0x9211ab0aU)];
    [instance setMessage:metaObject->getString((int32_t)0xc43b7853U)];
    [instance setMedia:metaObject->getObject((int32_t)0x598de2e7U)];
    [instance setEntities:metaObject->getArray((int32_t)0x97759865U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.inbox_date;
        values->insert(std::make_pair((int32_t)0xb15d3094U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.type;
        values->insert(std::make_pair((int32_t)0x9211ab0aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.message;
        values->insert(std::make_pair((int32_t)0xc43b7853U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.media;
        values->insert(std::make_pair((int32_t)0x598de2e7U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.entities;
        values->insert(std::make_pair((int32_t)0x97759865U, slot));
    }
}

@end

@implementation TLUpdate$updatePhoneCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xab0f6b1eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf21d3247U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updatePhoneCall *instance = [[TLUpdate$updatePhoneCall alloc] init];
    [instance setPhone_call:metaObject->getObject((int32_t)0x77bcd691U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.phone_call;
        values->insert(std::make_pair((int32_t)0x77bcd691U, slot));
    }
}

@end

@implementation TLUpdate$updatePhoneCallSignalingData

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2661bf09U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9bc80023U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updatePhoneCallSignalingData *instance = [[TLUpdate$updatePhoneCallSignalingData alloc] init];
    [instance setPhone_call_id:metaObject->getInt64((int32_t)0x5d388b94U)];
    [instance setData:metaObject->getBytes((int32_t)0xa361765dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.phone_call_id;
        values->insert(std::make_pair((int32_t)0x5d388b94U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.data;
        values->insert(std::make_pair((int32_t)0xa361765dU, slot));
    }
}

@end

@implementation TLUpdate$updateDialogPinned

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x19d27f3cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x20b73f55U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateDialogPinned *instance = [[TLUpdate$updateDialogPinned alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setFolder_id:metaObject->getInt32((int32_t)0xa8f1f444U)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.folder_id;
        values->insert(std::make_pair((int32_t)0xa8f1f444U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.peer;
        values->insert(std::make_pair((int32_t)0x9344c37dU, slot));
    }
}

@end

@implementation TLUpdate$updatePinnedDialogsMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8a78e15bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xdcd62630U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updatePinnedDialogsMeta *instance = [[TLUpdate$updatePinnedDialogsMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setFolder_id:metaObject->getInt32((int32_t)0xa8f1f444U)];
    [instance setOrder:metaObject->getArray((int32_t)0x40fe6817U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.folder_id;
        values->insert(std::make_pair((int32_t)0xa8f1f444U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.order;
        values->insert(std::make_pair((int32_t)0x40fe6817U, slot));
    }
}

@end

@implementation TLUpdate$updateLangPackTooLong

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x10c2404bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3a1c6b8aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLUpdate$updateLangPackTooLong *instance = [[TLUpdate$updateLangPackTooLong alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLUpdate$updateLangPack

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x56022f4dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf23b0fddU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateLangPack *instance = [[TLUpdate$updateLangPack alloc] init];
    [instance setDifference:metaObject->getObject((int32_t)0x780dfc2aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.difference;
        values->insert(std::make_pair((int32_t)0x780dfc2aU, slot));
    }
}

@end

@implementation TLUpdate$updateLangPackLanguageSuggested

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe99a0a35U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x26b51897U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateLangPackLanguageSuggested *instance = [[TLUpdate$updateLangPackLanguageSuggested alloc] init];
    [instance setLanguage:metaObject->getObject((int32_t)0x672497b4U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.language;
        values->insert(std::make_pair((int32_t)0x672497b4U, slot));
    }
}

@end

@implementation TLUpdate$updateFavedStickers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe511996dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x23cfb248U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLUpdate$updateFavedStickers *instance = [[TLUpdate$updateFavedStickers alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLUpdate$updateChannelReadMessagesContents

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x89893b45U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb26ed96eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateChannelReadMessagesContents *instance = [[TLUpdate$updateChannelReadMessagesContents alloc] init];
    [instance setChannel_id:metaObject->getInt64((int32_t)0x1cfcdb86U)];
    [instance setMessages:metaObject->getArray((int32_t)0x8c97b94fU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.channel_id;
        values->insert(std::make_pair((int32_t)0x1cfcdb86U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.messages;
        values->insert(std::make_pair((int32_t)0x8c97b94fU, slot));
    }
}

@end

@implementation TLUpdate$updateContactsReset

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7084a7beU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe32254ddU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLUpdate$updateContactsReset *instance = [[TLUpdate$updateContactsReset alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLUpdate$updateChannelAvailableMessages

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x70db6837U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x221242b5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateChannelAvailableMessages *instance = [[TLUpdate$updateChannelAvailableMessages alloc] init];
    [instance setChannel_id:metaObject->getInt64((int32_t)0x1cfcdb86U)];
    [instance setAvailable_min_id:metaObject->getInt32((int32_t)0x9e2c6fd0U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.channel_id;
        values->insert(std::make_pair((int32_t)0x1cfcdb86U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.available_min_id;
        values->insert(std::make_pair((int32_t)0x9e2c6fd0U, slot));
    }
}

@end

@implementation TLUpdate$updateReadFeedMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6fa68e41U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x221242b5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateReadFeedMeta *instance = [[TLUpdate$updateReadFeedMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setFeed_id:metaObject->getInt32((int32_t)0xf204bed5U)];
    [instance setMax_position:metaObject->getObject((int32_t)0x7d9baa49U)];
    [instance setUnread_count:metaObject->getInt32((int32_t)0xa6b586beU)];
    [instance setUnread_muted_count:metaObject->getInt32((int32_t)0xcbc42ccbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.feed_id;
        values->insert(std::make_pair((int32_t)0xf204bed5U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.max_position;
        values->insert(std::make_pair((int32_t)0x7d9baa49U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.unread_count;
        values->insert(std::make_pair((int32_t)0xa6b586beU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.unread_muted_count;
        values->insert(std::make_pair((int32_t)0xcbc42ccbU, slot));
    }
}

@end

@implementation TLUpdate$updateDialogUnreadMark

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe16459c3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x501214a2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateDialogUnreadMark *instance = [[TLUpdate$updateDialogUnreadMark alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.peer;
        values->insert(std::make_pair((int32_t)0x9344c37dU, slot));
    }
}

@end

@implementation TLFolderPeerEntry

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe9baa668U;
}

- (int32_t)TLconstructorName
{
    return -1;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return self;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLUpdate$updateFolderPeers : TLUpdate

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x19360dc0U;
}

- (int32_t)TLconstructorName
{
    return -1;
}

@end

@implementation TLUpdate$updateMessagePollModern

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd64c522bU;
}

- (int32_t)TLconstructorName
{
    return -1;
}

@end

@implementation TLUpdate$updateTranscribedAudio

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x0084cd5aU;
}

- (int32_t)TLconstructorName
{
    return -1;
}

@end

@implementation TLUpdate$updateWebViewResultSent

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1592b79dU;
}

- (int32_t)TLconstructorName
{
    return -1;
}

@end

@implementation TLUpdate$updateMessageReactionsSummary

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1e297bfaU;
}

- (int32_t)TLconstructorName
{
    return -1;
}

@end
@implementation TLUpdate$updateNewAuthorization

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8951abefU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xedb1c6b6U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateNewAuthorization *object = [[TLUpdate$updateNewAuthorization alloc] init];
    object.flags = metaObject->getInt32((int32_t)0x81915c23U);
    object.n_hash = metaObject->getInt64((int32_t)0xc152e470U);
    if ((object.flags >> 0) & 1)
    {
        object.date = metaObject->getInt32((int32_t)0xb76958baU);
        object.device = metaObject->getString((int32_t)0x8bec2723U);
        object.location = metaObject->getString((int32_t)0x504a1f06U);
    }
    return object;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypePrimitiveInt32;
        value.primitive.int32Value = self.flags;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0x81915c23U, value));
    }
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypePrimitiveInt64;
        value.primitive.int64Value = self.n_hash;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0xc152e470U, value));
    }
    if ((self.flags >> 0) & 1)
    {
        {
            TLConstructedValue value;
            value.type = TLConstructedValueTypePrimitiveInt32;
            value.primitive.int32Value = self.date;
            values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0xb76958baU, value));
        }
        {
            TLConstructedValue value;
            value.type = TLConstructedValueTypeString;
            value.nativeObject = self.device;
            values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0x8bec2723U, value));
        }
        {
            TLConstructedValue value;
            value.type = TLConstructedValueTypeString;
            value.nativeObject = self.location;
            values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0x504a1f06U, value));
        }
    }
}

@end

@implementation TLUpdate$updateGroupCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9d2216e0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9f9df423U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateGroupCall *instance = [[TLUpdate$updateGroupCall alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.peer;
        values->insert(std::make_pair((int32_t)0x9344c37dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.call;
        values->insert(std::make_pair((int32_t)0xd4cc3434U, slot));
    }
}

@end

@implementation TLUpdate$updateGroupCallMessage
- (int32_t)TLconstructorSignature
{
    return self.deletedIds != nil ? (int32_t)0x3e85e92cU : (int32_t)0xd8326f0dU;
}
@end

@implementation TLUpdate$updateGroupCallParticipants

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf2ebdb4eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x78a35b03U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateGroupCallParticipants *instance = [[TLUpdate$updateGroupCallParticipants alloc] init];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
    [instance setParticipants:metaObject->getArray((int32_t)0xe0e25c28U)];
    [instance setVersion:metaObject->getInt32((int32_t)0x4ea810e9U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.call;
        values->insert(std::make_pair((int32_t)0xd4cc3434U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.participants;
        values->insert(std::make_pair((int32_t)0xe0e25c28U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.version;
        values->insert(std::make_pair((int32_t)0x4ea810e9U, slot));
    }
}

@end

@implementation TLUpdate$updateGroupCallConnection

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb783982U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb3f6707eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateGroupCallConnection *instance = [[TLUpdate$updateGroupCallConnection alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setParams:metaObject->getObject((int32_t)0xb58ba8a1U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.params;
        values->insert(std::make_pair((int32_t)0xb58ba8a1U, slot));
    }
}

@end

@implementation TLUpdate$updatePendingJoinRequests

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7063c3dbU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4d88980eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updatePendingJoinRequests *instance = [[TLUpdate$updatePendingJoinRequests alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setRequests_pending:metaObject->getInt32((int32_t)0x77d136a6U)];
    [instance setRecent_requesters:metaObject->getArray((int32_t)0xd05f67ceU)];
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
        slot.primitive.int32Value = self.requests_pending;
        values->insert(std::make_pair((int32_t)0x77d136a6U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.recent_requesters;
        values->insert(std::make_pair((int32_t)0xd05f67ceU, slot));
    }
}

@end

@implementation TLUpdate$updateWalletState

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6ac3f2aaU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5eadc6f0U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdate$updateWalletState *instance = [[TLUpdate$updateWalletState alloc] init];
    [instance setState:metaObject->getObject((int32_t)0x449b9b4eU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.state;
        values->insert(std::make_pair((int32_t)0x449b9b4eU, slot));
    }
}

@end
