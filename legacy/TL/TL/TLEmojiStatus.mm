#import "TLEmojiStatus.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLEmojiStatus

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

@implementation TLEmojiStatus$emojiStatusEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2de11aaeU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd5d337d9U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLEmojiStatus$emojiStatusEmpty *instance = [[TLEmojiStatus$emojiStatusEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLEmojiStatus$emojiStatus

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe7ff068aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9fbde43fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLEmojiStatus$emojiStatus *instance = [[TLEmojiStatus$emojiStatus alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setDocument_id:metaObject->getInt64((int32_t)0xd3da094cU)];
    [instance setUntil:metaObject->getInt32((int32_t)0xbf7687d7U)];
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
        slot.primitive.int64Value = self.document_id;
        values->insert(std::make_pair((int32_t)0xd3da094cU, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.until;
        values->insert(std::make_pair((int32_t)0xbf7687d7U, slot));
    }
}

@end

@implementation TLEmojiStatus$emojiStatusCollectible

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7184603bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8350972bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLEmojiStatus$emojiStatusCollectible *instance = [[TLEmojiStatus$emojiStatusCollectible alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setCollectible_id:metaObject->getInt64((int32_t)0xc7801267U)];
    [instance setDocument_id:metaObject->getInt64((int32_t)0xd3da094cU)];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
    [instance setSlug:metaObject->getString((int32_t)0x72835c9dU)];
    [instance setPattern_document_id:metaObject->getInt64((int32_t)0x4fdfaadbU)];
    [instance setCenter_color:metaObject->getInt32((int32_t)0xf7b88cb2U)];
    [instance setEdge_color:metaObject->getInt32((int32_t)0x7f11f2e2U)];
    [instance setPattern_color:metaObject->getInt32((int32_t)0xeab3f952U)];
    [instance setText_color:metaObject->getInt32((int32_t)0x68bec839U)];
    [instance setUntil:metaObject->getInt32((int32_t)0xbf7687d7U)];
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
        slot.primitive.int64Value = self.collectible_id;
        values->insert(std::make_pair((int32_t)0xc7801267U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.document_id;
        values->insert(std::make_pair((int32_t)0xd3da094cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.slug;
        values->insert(std::make_pair((int32_t)0x72835c9dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.pattern_document_id;
        values->insert(std::make_pair((int32_t)0x4fdfaadbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.center_color;
        values->insert(std::make_pair((int32_t)0xf7b88cb2U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.edge_color;
        values->insert(std::make_pair((int32_t)0x7f11f2e2U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pattern_color;
        values->insert(std::make_pair((int32_t)0xeab3f952U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.text_color;
        values->insert(std::make_pair((int32_t)0x68bec839U, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.until;
        values->insert(std::make_pair((int32_t)0xbf7687d7U, slot));
    }
}

@end

@implementation TLEmojiStatus$inputEmojiStatusCollectible

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7141dbfU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x65469dc3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLEmojiStatus$inputEmojiStatusCollectible *instance = [[TLEmojiStatus$inputEmojiStatusCollectible alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setCollectible_id:metaObject->getInt64((int32_t)0xc7801267U)];
    [instance setUntil:metaObject->getInt32((int32_t)0xbf7687d7U)];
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
        slot.primitive.int64Value = self.collectible_id;
        values->insert(std::make_pair((int32_t)0xc7801267U, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.until;
        values->insert(std::make_pair((int32_t)0xbf7687d7U, slot));
    }
}

@end
