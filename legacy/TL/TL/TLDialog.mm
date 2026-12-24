#import "TLDialog.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLPeer.h"
#import "TLPeerNotifySettings.h"
#import "TLDraftMessage.h"

@implementation TLDialog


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

@implementation TLDialog$dialogMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x40a2811dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7e8654c8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLDialog$dialogMeta *instance = [[TLDialog$dialogMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setTop_message:metaObject->getInt32((int32_t)0x8cecb775U)];
    [instance setRead_inbox_max_id:metaObject->getInt32((int32_t)0xf4c35301U)];
    [instance setRead_outbox_max_id:metaObject->getInt32((int32_t)0x2317b2adU)];
    [instance setUnread_count:metaObject->getInt32((int32_t)0xa6b586beU)];
    [instance setUnread_mentions_count:metaObject->getInt32((int32_t)0xe73ad0c0U)];
    [instance setFolder_id:metaObject->getInt32((int32_t)0xa8f1f444U)];
    [instance setNotify_settings:metaObject->getObject((int32_t)0xfa59265U)];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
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
        slot.primitive.int32Value = self.unread_mentions_count;
        values->insert(std::make_pair((int32_t)0xe73ad0c0U, slot));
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
        slot.nativeObject = self.notify_settings;
        values->insert(std::make_pair((int32_t)0xfa59265U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.draft;
        values->insert(std::make_pair((int32_t)0x67a43482U, slot));
    }
}

@end

@implementation TLDialog$dialogFeedMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9f8bb40eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd82d069aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLDialog$dialogFeedMeta *instance = [[TLDialog$dialogFeedMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setTop_message:metaObject->getInt32((int32_t)0x8cecb775U)];
    [instance setFeed_id:metaObject->getInt32((int32_t)0xf204bed5U)];
    [instance setFeed_other_channels:metaObject->getObject((int32_t)0x9117449bU)];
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
        slot.primitive.int32Value = self.feed_id;
        values->insert(std::make_pair((int32_t)0xf204bed5U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.feed_other_channels;
        values->insert(std::make_pair((int32_t)0x9117449bU, slot));
    }
}

@end
