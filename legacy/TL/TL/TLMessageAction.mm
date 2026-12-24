#import "TLMessageAction.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLPhoto.h"
#import "TLInputGroupCall.h"

@implementation TLMessageAction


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

@implementation TLMessageAction$messageActionEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb6aef7b0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x510bb26aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLMessageAction$messageActionEmpty *instance = [[TLMessageAction$messageActionEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLMessageAction$messageActionChatCreate

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa6638b9aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x6dbcb651U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionChatCreate *instance = [[TLMessageAction$messageActionChatCreate alloc] init];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end

@implementation TLMessageAction$messageActionChatEditTitle

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb5a1ce5aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb765cec5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionChatEditTitle *instance = [[TLMessageAction$messageActionChatEditTitle alloc] init];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
}

@end

@implementation TLMessageAction$messageActionChatEditPhoto

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7fcb13a8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x95d33c18U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionChatEditPhoto *instance = [[TLMessageAction$messageActionChatEditPhoto alloc] init];
    [instance setPhoto:metaObject->getObject((int32_t)0xe6c52372U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.photo;
        values->insert(std::make_pair((int32_t)0xe6c52372U, slot));
    }
}

@end

@implementation TLMessageAction$messageActionChatDeletePhoto

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x95e3fbefU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb7e0dd8fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLMessageAction$messageActionChatDeletePhoto *instance = [[TLMessageAction$messageActionChatDeletePhoto alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLMessageAction$messageActionChatDeleteUser

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb2ae9b0cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3481dd7eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionChatDeleteUser *instance = [[TLMessageAction$messageActionChatDeleteUser alloc] init];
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

@implementation TLMessageAction$messageActionSentRequest

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xfc479b0fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1faf63c6U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionSentRequest *instance = [[TLMessageAction$messageActionSentRequest alloc] init];
    [instance setHas_phone:metaObject->getBool((int32_t)0x217cda81U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.has_phone;
        values->insert(std::make_pair((int32_t)0x217cda81U, slot));
    }
}

@end

@implementation TLMessageAction$messageActionAcceptRequest

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7f07d76cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc771c6cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLMessageAction$messageActionAcceptRequest *instance = [[TLMessageAction$messageActionAcceptRequest alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLMessageAction$messageActionChatJoinedByLink

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf89cf5e8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x949ac2acU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionChatJoinedByLink *instance = [[TLMessageAction$messageActionChatJoinedByLink alloc] init];
    [instance setInviter_id:metaObject->getInt64((int32_t)0x9ddfbd93U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.inviter_id;
        values->insert(std::make_pair((int32_t)0x9ddfbd93U, slot));
    }
}

@end

@implementation TLMessageAction$messageActionChannelCreate

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x95d2ac92U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xde6ac75eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionChannelCreate *instance = [[TLMessageAction$messageActionChannelCreate alloc] init];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
}

@end

@implementation TLMessageAction$messageActionChannelToggleComments

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf2863903U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x19080453U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionChannelToggleComments *instance = [[TLMessageAction$messageActionChannelToggleComments alloc] init];
    [instance setEnabled:metaObject->getBool((int32_t)0x335ec0eeU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.enabled;
        values->insert(std::make_pair((int32_t)0x335ec0eeU, slot));
    }
}

@end

@implementation TLMessageAction$messageActionChatMigrateTo

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x51bdb021U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa414884fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionChatMigrateTo *instance = [[TLMessageAction$messageActionChatMigrateTo alloc] init];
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

@implementation TLMessageAction$messageActionChatDeactivate

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x64ad20a8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5474cbdaU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLMessageAction$messageActionChatDeactivate *instance = [[TLMessageAction$messageActionChatDeactivate alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLMessageAction$messageActionChatActivate

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x40ad8cb2U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7613c945U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLMessageAction$messageActionChatActivate *instance = [[TLMessageAction$messageActionChatActivate alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLMessageAction$messageActionChannelMigrateFrom

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb055eaeeU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb37541c7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionChannelMigrateFrom *instance = [[TLMessageAction$messageActionChannelMigrateFrom alloc] init];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
    [instance setChat_id:metaObject->getInt64((int32_t)0x7234457cU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.chat_id;
        values->insert(std::make_pair((int32_t)0x7234457cU, slot));
    }
}

@end

@implementation TLMessageAction$messageActionChatAddUser

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x488a7337U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf4f77cb2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionChatAddUser *instance = [[TLMessageAction$messageActionChatAddUser alloc] init];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end

@implementation TLMessageAction$messageActionChatAddUserLegacy

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5e3cfc4bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9bfff3e5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionChatAddUserLegacy *instance = [[TLMessageAction$messageActionChatAddUserLegacy alloc] init];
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

@implementation TLMessageAction$messageActionPinMessage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x94bd38edU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xce93aa0U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLMessageAction$messageActionPinMessage *instance = [[TLMessageAction$messageActionPinMessage alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLMessageAction$messageActionHistoryClear

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9fbab604U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8e5afb58U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLMessageAction$messageActionHistoryClear *instance = [[TLMessageAction$messageActionHistoryClear alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLMessageAction$messageActionGameScore

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x92a72876U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4e1def96U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionGameScore *instance = [[TLMessageAction$messageActionGameScore alloc] init];
    [instance setGame_id:metaObject->getInt64((int32_t)0xdac07ef4U)];
    [instance setScore:metaObject->getInt32((int32_t)0xe2546678U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.game_id;
        values->insert(std::make_pair((int32_t)0xdac07ef4U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.score;
        values->insert(std::make_pair((int32_t)0xe2546678U, slot));
    }
}

@end

@implementation TLMessageAction$messageActionPaymentSent

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x40699cd0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9c224127U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionPaymentSent *instance = [[TLMessageAction$messageActionPaymentSent alloc] init];
    [instance setCurrency:metaObject->getString((int32_t)0xd2a84177U)];
    [instance setTotal_amount:metaObject->getInt64((int32_t)0x662699d7U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.currency;
        values->insert(std::make_pair((int32_t)0xd2a84177U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.total_amount;
        values->insert(std::make_pair((int32_t)0x662699d7U, slot));
    }
}

@end

@implementation TLMessageAction$messageActionScreenshotTaken

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4792929bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x496da402U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLMessageAction$messageActionScreenshotTaken *instance = [[TLMessageAction$messageActionScreenshotTaken alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLMessageAction$messageActionCustomAction

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xfae69f56U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x45995670U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionCustomAction *instance = [[TLMessageAction$messageActionCustomAction alloc] init];
    [instance setMessage:metaObject->getString((int32_t)0xc43b7853U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.message;
        values->insert(std::make_pair((int32_t)0xc43b7853U, slot));
    }
}

@end

@implementation TLMessageAction$messageActionBotAllowed

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xabe9affeU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe6f2dbf1U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionBotAllowed *instance = [[TLMessageAction$messageActionBotAllowed alloc] init];
    [instance setDomain:metaObject->getString((int32_t)0x4bfcaf2cU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.domain;
        values->insert(std::make_pair((int32_t)0x4bfcaf2cU, slot));
    }
}

@end

@implementation TLMessageAction$messageActionSecureValuesSent

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd95c6154U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc1f61281U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionSecureValuesSent *instance = [[TLMessageAction$messageActionSecureValuesSent alloc] init];
    [instance setTypes:metaObject->getArray((int32_t)0x32251ae0U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.types;
        values->insert(std::make_pair((int32_t)0x32251ae0U, slot));
    }
}

@end

@implementation TLMessageAction$messageActionChatJoinedByRequest

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xebbca3cbU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x88b6f1d2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLMessageAction$messageActionChatJoinedByRequest *instance = [[TLMessageAction$messageActionChatJoinedByRequest alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLMessageAction$messageActionPaidMessagesRefunded

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xac1f1fcdU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x84abf3d8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionPaidMessagesRefunded *instance = [[TLMessageAction$messageActionPaidMessagesRefunded alloc] init];
    [instance setCount:metaObject->getInt32((int32_t)0x5fa6aa74U)];
    [instance setStars:metaObject->getInt64((int32_t)0x701c16a6U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.count;
        values->insert(std::make_pair((int32_t)0x5fa6aa74U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.stars;
        values->insert(std::make_pair((int32_t)0x701c16a6U, slot));
    }
}

@end

@implementation TLMessageAction$messageActionPaidMessagesPrice

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x84b88578U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2339ca7dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionPaidMessagesPrice *instance = [[TLMessageAction$messageActionPaidMessagesPrice alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setStars:metaObject->getInt64((int32_t)0x701c16a6U)];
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
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.stars;
        values->insert(std::make_pair((int32_t)0x701c16a6U, slot));
    }
}

@end

@implementation TLMessageAction$messageActionNoPaidMessagesTokenUsed

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc1d2f1c6U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa06f5b73U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLMessageAction$messageActionNoPaidMessagesTokenUsed *instance = [[TLMessageAction$messageActionNoPaidMessagesTokenUsed alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLMessageAction$messageActionGroupCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7a0d7f42U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x89a14575U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionGroupCall *instance = [[TLMessageAction$messageActionGroupCall alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
    [instance setDuration:metaObject->getInt32((int32_t)0xac00f752U)];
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
        slot.nativeObject = self.call;
        values->insert(std::make_pair((int32_t)0xd4cc3434U, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.duration;
        values->insert(std::make_pair((int32_t)0xac00f752U, slot));
    }
}

@end

@implementation TLMessageAction$messageActionInviteToGroupCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x502f92f7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x32f3cc5dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionInviteToGroupCall *instance = [[TLMessageAction$messageActionInviteToGroupCall alloc] init];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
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
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end

@implementation TLMessageAction$messageActionGroupCallScheduled

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb3a07661U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4d6748cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageAction$messageActionGroupCallScheduled *instance = [[TLMessageAction$messageActionGroupCallScheduled alloc] init];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
    [instance setSchedule_date:metaObject->getInt32((int32_t)0x542b3e4bU)];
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
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.schedule_date;
        values->insert(std::make_pair((int32_t)0x542b3e4bU, slot));
    }
}

@end
