#import "TLInputWebDocument.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLInputWebDocument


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

@implementation TLInputWebDocument$inputWebDocument

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9bed434dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x20c2ded4U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputWebDocument$inputWebDocument *instance = [[TLInputWebDocument$inputWebDocument alloc] init];
    [instance setUrl:metaObject->getString((int32_t)0xeaf7861eU)];
    [instance setSize:metaObject->getInt32((int32_t)0x5a228f5eU)];
    [instance setMime_type:metaObject->getString((int32_t)0xcd8e470bU)];
    [instance setAttributes:metaObject->getArray((int32_t)0xb339a07aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.url;
        values->insert(std::make_pair((int32_t)0xeaf7861eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.size;
        values->insert(std::make_pair((int32_t)0x5a228f5eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.mime_type;
        values->insert(std::make_pair((int32_t)0xcd8e470bU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.attributes;
        values->insert(std::make_pair((int32_t)0xb339a07aU, slot));
    }
}

@end
