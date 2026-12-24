#import "TLLangPackString.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLLangPackString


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

@implementation TLLangPackString$langPackString

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xcad181f6U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xcf2cb57aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLLangPackString$langPackString *instance = [[TLLangPackString$langPackString alloc] init];
    [instance setKey:metaObject->getString((int32_t)0x6d6f838dU)];
    [instance setValue:metaObject->getString((int32_t)0xf348b8d4U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.key;
        values->insert(std::make_pair((int32_t)0x6d6f838dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.value;
        values->insert(std::make_pair((int32_t)0xf348b8d4U, slot));
    }
}

@end

@implementation TLLangPackString$langPackStringPluralized

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa2fe21daU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8510bef6U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLLangPackString$langPackStringPluralized *instance = [[TLLangPackString$langPackStringPluralized alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setKey:metaObject->getString((int32_t)0x6d6f838dU)];
    [instance setZero_value:metaObject->getString((int32_t)0xd870b126U)];
    [instance setOne_value:metaObject->getString((int32_t)0x82849a94U)];
    [instance setTwo_value:metaObject->getString((int32_t)0x49975766U)];
    [instance setFew_value:metaObject->getString((int32_t)0x4c94f65eU)];
    [instance setMany_value:metaObject->getString((int32_t)0x86ff5a67U)];
    [instance setOther_value:metaObject->getString((int32_t)0x5b8001c0U)];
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
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.key;
        values->insert(std::make_pair((int32_t)0x6d6f838dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.zero_value;
        values->insert(std::make_pair((int32_t)0xd870b126U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.one_value;
        values->insert(std::make_pair((int32_t)0x82849a94U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.two_value;
        values->insert(std::make_pair((int32_t)0x49975766U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.few_value;
        values->insert(std::make_pair((int32_t)0x4c94f65eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.many_value;
        values->insert(std::make_pair((int32_t)0x86ff5a67U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.other_value;
        values->insert(std::make_pair((int32_t)0x5b8001c0U, slot));
    }
}

@end

@implementation TLLangPackString$langPackStringDeleted

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2979eeb2U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x94a916afU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLLangPackString$langPackStringDeleted *instance = [[TLLangPackString$langPackStringDeleted alloc] init];
    [instance setKey:metaObject->getString((int32_t)0x6d6f838dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.key;
        values->insert(std::make_pair((int32_t)0x6d6f838dU, slot));
    }
}

@end
