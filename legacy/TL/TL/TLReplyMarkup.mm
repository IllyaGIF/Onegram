#import "TLReplyMarkup.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLReplyMarkup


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

@implementation TLReplyMarkup$replyKeyboardHide

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa03e5b85U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4fd88fbdU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLReplyMarkup$replyKeyboardHide *instance = [[TLReplyMarkup$replyKeyboardHide alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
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
}

@end

@implementation TLReplyMarkup$replyKeyboardForceReply

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf4108aa0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8f52bf3fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLReplyMarkup$replyKeyboardForceReply *instance = [[TLReplyMarkup$replyKeyboardForceReply alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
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
}

@end

@implementation TLReplyMarkup$replyKeyboardMarkup

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3502758cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x82aadd81U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLReplyMarkup$replyKeyboardMarkup *instance = [[TLReplyMarkup$replyKeyboardMarkup alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setRows:metaObject->getArray((int32_t)0x441aa5c6U)];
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
        slot.nativeObject = self.rows;
        values->insert(std::make_pair((int32_t)0x441aa5c6U, slot));
    }
}

@end

@implementation TLReplyMarkup$replyInlineMarkup

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb2b15770U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb4cb9b07U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLReplyMarkup$replyInlineMarkup *instance = [[TLReplyMarkup$replyInlineMarkup alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setRows:metaObject->getArray((int32_t)0x441aa5c6U)];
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
        slot.nativeObject = self.rows;
        values->insert(std::make_pair((int32_t)0x441aa5c6U, slot));
    }
}

@end
