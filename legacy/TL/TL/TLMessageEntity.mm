#import "TLMessageEntity.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputUser.h"

@implementation TLMessageEntity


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

@implementation TLMessageEntity$messageEntityUnknown

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xbb92ba95U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x49391fa8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntityUnknown *instance = [[TLMessageEntity$messageEntityUnknown alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntityMention

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xfa04579dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xec0b00e2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntityMention *instance = [[TLMessageEntity$messageEntityMention alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntityHashtag

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6f635b0dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc5e2530dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntityHashtag *instance = [[TLMessageEntity$messageEntityHashtag alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntityBotCommand

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6cef8ac7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7731806eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntityBotCommand *instance = [[TLMessageEntity$messageEntityBotCommand alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntityUrl

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6ed02538U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf95ff8acU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntityUrl *instance = [[TLMessageEntity$messageEntityUrl alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntityEmail

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x64e475c2U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbdc7f80U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntityEmail *instance = [[TLMessageEntity$messageEntityEmail alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntityBold

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xbd610bc9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe4046999U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntityBold *instance = [[TLMessageEntity$messageEntityBold alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntityItalic

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x826f8b60U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1d3611f9U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntityItalic *instance = [[TLMessageEntity$messageEntityItalic alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntityCode

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x28a20571U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe801ecaU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntityCode *instance = [[TLMessageEntity$messageEntityCode alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntityPre

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x73924be0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xebd4d098U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntityPre *instance = [[TLMessageEntity$messageEntityPre alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    [instance setLanguage:metaObject->getString((int32_t)0x672497b4U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.language;
        values->insert(std::make_pair((int32_t)0x672497b4U, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntityTextUrl

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x76a6d327U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x6c3e5402U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntityTextUrl *instance = [[TLMessageEntity$messageEntityTextUrl alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    [instance setUrl:metaObject->getString((int32_t)0xeaf7861eU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.url;
        values->insert(std::make_pair((int32_t)0xeaf7861eU, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntityMentionName

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x352dca58U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe727402cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntityMentionName *instance = [[TLMessageEntity$messageEntityMentionName alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
}

@end

@implementation TLMessageEntity$inputMessageEntityMentionName

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x208e68c9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7b78b06fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$inputMessageEntityMentionName *instance = [[TLMessageEntity$inputMessageEntityMentionName alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    [instance setUser_id:metaObject->getObject((int32_t)0xafdf4073U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntityPhone

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9b69e34bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc517c26eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntityPhone *instance = [[TLMessageEntity$messageEntityPhone alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntityCashtag

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4c4e743fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd5af324cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntityCashtag *instance = [[TLMessageEntity$messageEntityCashtag alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntityUnderline

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9c4e7e8bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7d0294e3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntityUnderline *instance = [[TLMessageEntity$messageEntityUnderline alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntityStrike

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xbf0693d4U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x51f33b58U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntityStrike *instance = [[TLMessageEntity$messageEntityStrike alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntitySpoiler

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x32ca960fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe84710f3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageEntity$messageEntitySpoiler *instance = [[TLMessageEntity$messageEntitySpoiler alloc] init];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end

@implementation TLMessageEntity$messageEntityCustomEmoji

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc8cf05f8U;
}

- (int32_t)TLconstructorName
{
    return -1;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

- (void)TLserialize:(NSOutputStream *)os
{
    [os writeInt32:self.offset];
    [os writeInt32:self.length];
    [os writeInt64:_document_id];
}

@end

@implementation TLMessageEntity$messageEntityBlockquote

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf1ccaaacU;
}

- (int32_t)TLconstructorName
{
    return -1;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

- (void)TLserialize:(NSOutputStream *)os
{
    [os writeInt32:_flags];
    [os writeInt32:self.offset];
    [os writeInt32:self.length];
}

@end

@implementation TLMessageEntity$messageEntityFormattedDate

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x904ac7c7U;
}

- (int32_t)TLconstructorName
{
    return -1;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

- (void)TLserialize:(NSOutputStream *)os
{
    [os writeInt32:_flags];
    [os writeInt32:self.offset];
    [os writeInt32:self.length];
    [os writeInt32:_date];
}

@end
