#import "TLChatReactions.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLChatReactions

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

@implementation TLChatReactions$chatReactionsNone

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xeafc32bcU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb97c27d5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLChatReactions$chatReactionsNone *instance = [[TLChatReactions$chatReactionsNone alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLChatReactions$chatReactionsAll

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x52928bcaU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xde771355U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChatReactions$chatReactionsAll *instance = [[TLChatReactions$chatReactionsAll alloc] init];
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

@implementation TLChatReactions$chatReactionsSome

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x661d4037U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x28af091fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChatReactions$chatReactionsSome *instance = [[TLChatReactions$chatReactionsSome alloc] init];
    [instance setReactions:metaObject->getArray((int32_t)0xfba6d409U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.reactions;
        values->insert(std::make_pair((int32_t)0xfba6d409U, slot));
    }
}

@end
