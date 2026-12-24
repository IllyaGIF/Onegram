#import "TLInputReplyTo.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"

@implementation TLInputReplyTo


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

@implementation TLInputReplyTo$inputReplyToMessage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x75c1ad70U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x93e649c9U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputReplyTo$inputReplyToMessage *instance = [[TLInputReplyTo$inputReplyToMessage alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setReply_to_msg_id:metaObject->getInt32((int32_t)0x598ed37bU)];
    [instance setTop_msg_id:metaObject->getInt32((int32_t)0xa751959U)];
    [instance setReply_to_peer_id:metaObject->getObject((int32_t)0x5ab5e24aU)];
    [instance setQuote_text:metaObject->getString((int32_t)0xe7c4f588U)];
    [instance setQuote_entities:metaObject->getArray((int32_t)0xa86477bfU)];
    [instance setQuote_offset:metaObject->getInt32((int32_t)0xac46f1b6U)];
    [instance setMonoforum_peer_id:metaObject->getObject((int32_t)0x5e0016bbU)];
    [instance setTodo_item_id:metaObject->getInt32((int32_t)0x407f2ee1U)];
    [instance setPoll_option:metaObject->getBytes((int32_t)0xe3ea8a4fU)];
    [instance setQuote_rich:metaObject->getArray((int32_t)0xa29373c7U)];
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
        slot.primitive.int32Value = self.reply_to_msg_id;
        values->insert(std::make_pair((int32_t)0x598ed37bU, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.top_msg_id;
        values->insert(std::make_pair((int32_t)0xa751959U, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.reply_to_peer_id;
        values->insert(std::make_pair((int32_t)0x5ab5e24aU, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.quote_text;
        values->insert(std::make_pair((int32_t)0xe7c4f588U, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.quote_entities;
        values->insert(std::make_pair((int32_t)0xa86477bfU, slot));
    }
    if ((self.flags >> 4) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.quote_offset;
        values->insert(std::make_pair((int32_t)0xac46f1b6U, slot));
    }
    if ((self.flags >> 5) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.monoforum_peer_id;
        values->insert(std::make_pair((int32_t)0x5e0016bbU, slot));
    }
    if ((self.flags >> 6) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.todo_item_id;
        values->insert(std::make_pair((int32_t)0x407f2ee1U, slot));
    }
    if ((self.flags >> 7) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.poll_option;
        values->insert(std::make_pair((int32_t)0xe3ea8a4fU, slot));
    }
    if ((self.flags >> 8) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.quote_rich;
        values->insert(std::make_pair((int32_t)0xa29373c7U, slot));
    }
}

@end
