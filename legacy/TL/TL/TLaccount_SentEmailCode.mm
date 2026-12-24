#import "TLaccount_SentEmailCode.h"

@implementation TLaccount_SentEmailCode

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

@implementation TLaccount_SentEmailCode$account_sentEmailCode

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x811f854fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x95c4f46eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLaccount_SentEmailCode$account_sentEmailCode *instance = [[TLaccount_SentEmailCode$account_sentEmailCode alloc] init];
    [instance setEmail_pattern:metaObject->getString((int32_t)0x2499ca21U)];
    [instance setLength:metaObject->getInt32((int32_t)0x18492126U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.email_pattern;
        values->insert(std::make_pair((int32_t)0x2499ca21U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.length;
        values->insert(std::make_pair((int32_t)0x18492126U, slot));
    }
}

@end
