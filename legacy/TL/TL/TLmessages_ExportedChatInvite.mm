#import "TLmessages_ExportedChatInvite.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLExportedChatInvite.h"

@implementation TLmessages_ExportedChatInvite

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

@implementation TLmessages_ExportedChatInvite$messages_exportedChatInvite

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1871be50U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8a6364f0U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_ExportedChatInvite$messages_exportedChatInvite *instance = [[TLmessages_ExportedChatInvite$messages_exportedChatInvite alloc] init];
    [instance setInvite:metaObject->getObject((int32_t)0x97e48e45U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.invite;
        values->insert(std::make_pair((int32_t)0x97e48e45U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end

@implementation TLmessages_ExportedChatInvite$messages_exportedChatInviteReplaced

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x222600efU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x898cf280U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_ExportedChatInvite$messages_exportedChatInviteReplaced *instance = [[TLmessages_ExportedChatInvite$messages_exportedChatInviteReplaced alloc] init];
    [instance setInvite:metaObject->getObject((int32_t)0x97e48e45U)];
    [instance setN_new_invite:metaObject->getObject((int32_t)0xac192ea7U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.invite;
        values->insert(std::make_pair((int32_t)0x97e48e45U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.n_new_invite;
        values->insert(std::make_pair((int32_t)0xac192ea7U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end
