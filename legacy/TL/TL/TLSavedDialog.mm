#import "TLSavedDialog.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLPeer.h"
#import "TLDraftMessage.h"

@implementation TLSavedDialog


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

@implementation TLSavedDialog$savedDialog

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xbd87cb6cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5b23dd46U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLSavedDialog$savedDialog *instance = [[TLSavedDialog$savedDialog alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setTop_message:metaObject->getInt32((int32_t)0x8cecb775U)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.top_message;
        values->insert(std::make_pair((int32_t)0x8cecb775U, slot));
    }
}

@end

@implementation TLSavedDialog$monoForumDialog

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x64407ea7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8c923255U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLSavedDialog$monoForumDialog *instance = [[TLSavedDialog$monoForumDialog alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setTop_message:metaObject->getInt32((int32_t)0x8cecb775U)];
    [instance setRead_inbox_max_id:metaObject->getInt32((int32_t)0xf4c35301U)];
    [instance setRead_outbox_max_id:metaObject->getInt32((int32_t)0x2317b2adU)];
    [instance setUnread_count:metaObject->getInt32((int32_t)0xa6b586beU)];
    [instance setUnread_reactions_count:metaObject->getInt32((int32_t)0xfe6fec98U)];
    [instance setDraft:metaObject->getObject((int32_t)0x67a43482U)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.top_message;
        values->insert(std::make_pair((int32_t)0x8cecb775U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.read_inbox_max_id;
        values->insert(std::make_pair((int32_t)0xf4c35301U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.read_outbox_max_id;
        values->insert(std::make_pair((int32_t)0x2317b2adU, slot));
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
        slot.primitive.int32Value = self.unread_reactions_count;
        values->insert(std::make_pair((int32_t)0xfe6fec98U, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.draft;
        values->insert(std::make_pair((int32_t)0x67a43482U, slot));
    }
}

@end
