#import "TLhelp_DeepLinkInfo.h"

@implementation TLhelp_DeepLinkInfo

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

@implementation TLhelp_DeepLinkInfo$help_deepLinkInfoEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x66afa166U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd10f80c7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLhelp_DeepLinkInfo$help_deepLinkInfoEmpty *instance = [[TLhelp_DeepLinkInfo$help_deepLinkInfoEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLhelp_DeepLinkInfo$help_deepLinkInfoMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6a4ee832U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1d5eec1bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLhelp_DeepLinkInfo$help_deepLinkInfoMeta *instance = [[TLhelp_DeepLinkInfo$help_deepLinkInfoMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setMessage:metaObject->getString((int32_t)0xc43b7853U)];
    [instance setEntities:metaObject->getArray((int32_t)0x97759865U)];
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
        slot.nativeObject = self.message;
        values->insert(std::make_pair((int32_t)0xc43b7853U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.entities;
        values->insert(std::make_pair((int32_t)0x97759865U, slot));
    }
}

@end
