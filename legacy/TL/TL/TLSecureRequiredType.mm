#import "TLSecureRequiredType.h"

@implementation TLSecureRequiredType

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

@implementation TLSecureRequiredType$secureRequiredType

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x829d99daU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x63e2a3d6U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLSecureRequiredType$secureRequiredType *instance = [[TLSecureRequiredType$secureRequiredType alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setType:metaObject->getObject((int32_t)0x9211ab0aU)];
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
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.type;
        values->insert(std::make_pair((int32_t)0x9211ab0aU, slot));
    }
}

@end

@implementation TLSecureRequiredType$secureRequiredTypeOneOf

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x27477b4U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1034479aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLSecureRequiredType$secureRequiredTypeOneOf *instance = [[TLSecureRequiredType$secureRequiredTypeOneOf alloc] init];
    [instance setTypes:metaObject->getArray((int32_t)0x32251ae0U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.types;
        values->insert(std::make_pair((int32_t)0x32251ae0U, slot));
    }
}

@end
