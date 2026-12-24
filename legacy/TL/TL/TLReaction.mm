#import "TLReaction.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLReaction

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

@implementation TLReaction$reactionEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x79f5d419U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3a9f6053U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLReaction$reactionEmpty *instance = [[TLReaction$reactionEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLReaction$reactionEmoji

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1b2286b8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x984d7bf6U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLReaction$reactionEmoji *instance = [[TLReaction$reactionEmoji alloc] init];
    [instance setEmoticon:metaObject->getString((int32_t)0x9458ad3aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.emoticon;
        values->insert(std::make_pair((int32_t)0x9458ad3aU, slot));
    }
}

@end

@implementation TLReaction$reactionCustomEmoji

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8935fc73U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xcad8dcf8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLReaction$reactionCustomEmoji *instance = [[TLReaction$reactionCustomEmoji alloc] init];
    [instance setDocument_id:metaObject->getInt64((int32_t)0xd3da094cU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.document_id;
        values->insert(std::make_pair((int32_t)0xd3da094cU, slot));
    }
}

@end

@implementation TLReaction$reactionPaid

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x523da4ebU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x89a9cb47U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLReaction$reactionPaid *instance = [[TLReaction$reactionPaid alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
