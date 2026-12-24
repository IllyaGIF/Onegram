#import "TLMessageFwdHeader.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLPeer.h"

@implementation TLMessageFwdHeader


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

@implementation TLMessageFwdHeader$messageFwdHeaderMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc65d2824U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xff8f2d02U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageFwdHeader$messageFwdHeaderMeta *instance = [[TLMessageFwdHeader$messageFwdHeaderMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setFrom_id:metaObject->getInt64((int32_t)0xf39a7861U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setChannel_id:metaObject->getInt64((int32_t)0x1cfcdb86U)];
    [instance setChannel_post:metaObject->getInt32((int32_t)0x2c34eb97U)];
    [instance setPost_author:metaObject->getString((int32_t)0x6d88316U)];
    [instance setSaved_from_peer:metaObject->getObject((int32_t)0xf8e00e47U)];
    [instance setSaved_from_msg_id:metaObject->getInt32((int32_t)0x962e7bb0U)];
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
        slot.primitive.int64Value = self.from_id;
        values->insert(std::make_pair((int32_t)0xf39a7861U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.channel_id;
        values->insert(std::make_pair((int32_t)0x1cfcdb86U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.channel_post;
        values->insert(std::make_pair((int32_t)0x2c34eb97U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.post_author;
        values->insert(std::make_pair((int32_t)0x6d88316U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.saved_from_peer;
        values->insert(std::make_pair((int32_t)0xf8e00e47U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.saved_from_msg_id;
        values->insert(std::make_pair((int32_t)0x962e7bb0U, slot));
    }
}

@end

