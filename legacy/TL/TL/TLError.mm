#import "TLError.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLError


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

@implementation TLError$error

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc4b9f9bbU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa0494afbU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLError$error *instance = [[TLError$error alloc] init];
    [instance setCode:metaObject->getInt32((int32_t)0x806ab544U)];
    [instance setText:metaObject->getString((int32_t)0x94f1580dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.code;
        values->insert(std::make_pair((int32_t)0x806ab544U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
}

@end

@implementation TLError$richError

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x59aefc57U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1d86ae1fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLError$richError *instance = [[TLError$richError alloc] init];
    [instance setCode:metaObject->getInt32((int32_t)0x806ab544U)];
    [instance setType:metaObject->getString((int32_t)0x9211ab0aU)];
    [instance setN_description:metaObject->getString((int32_t)0x9e47ce86U)];
    [instance setDebug:metaObject->getString((int32_t)0x859bf05aU)];
    [instance setRequest_params:metaObject->getString((int32_t)0xb8ccdd50U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.code;
        values->insert(std::make_pair((int32_t)0x806ab544U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.type;
        values->insert(std::make_pair((int32_t)0x9211ab0aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.n_description;
        values->insert(std::make_pair((int32_t)0x9e47ce86U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.debug;
        values->insert(std::make_pair((int32_t)0x859bf05aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.request_params;
        values->insert(std::make_pair((int32_t)0xb8ccdd50U, slot));
    }
}

@end
