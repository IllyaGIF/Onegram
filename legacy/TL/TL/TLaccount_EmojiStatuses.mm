#import "TLaccount_EmojiStatuses.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLaccount_EmojiStatuses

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

@implementation TLaccount_EmojiStatuses$account_emojiStatusesNotModified

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd08ce645U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3a00026bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLaccount_EmojiStatuses$account_emojiStatusesNotModified *instance = [[TLaccount_EmojiStatuses$account_emojiStatusesNotModified alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLaccount_EmojiStatuses$account_emojiStatuses

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x90c467d1U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xdbd47ee5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLaccount_EmojiStatuses$account_emojiStatuses *instance = [[TLaccount_EmojiStatuses$account_emojiStatuses alloc] init];
    [instance setN_hash:metaObject->getInt64((int32_t)0xc152e470U)];
    [instance setStatuses:metaObject->getArray((int32_t)0x43a07381U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_hash;
        values->insert(std::make_pair((int32_t)0xc152e470U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.statuses;
        values->insert(std::make_pair((int32_t)0x43a07381U, slot));
    }
}

@end
