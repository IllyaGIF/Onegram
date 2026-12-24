#import "TLRPCupload_getWebFile.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputWebFileLocation.h"
#import "TLupload_WebFile.h"

@implementation TLRPCupload_getWebFile

- (int)layerVersion
{
    return 64;
}

- (int)impliedResponseSignature
{
    return (int)0x21e753bcU;
}

- (Class)responseClass
{
    return [TLupload_WebFile class];
}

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

@implementation TLRPCupload_getWebFile$upload_getWebFile

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x24e6818dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x55387f90U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCupload_getWebFile$upload_getWebFile *instance = [[TLRPCupload_getWebFile$upload_getWebFile alloc] init];
    [instance setLocation:metaObject->getObject((int32_t)0x504a1f06U)];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setLimit:metaObject->getInt32((int32_t)0xb8433fcaU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.location;
        values->insert(std::make_pair((int32_t)0x504a1f06U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.limit;
        values->insert(std::make_pair((int32_t)0xb8433fcaU, slot));
    }
}

@end
