#import "TLPhoneCallProtocol.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLPhoneCallProtocol


- (int32_t)TLconstructorSignature
{
    return 0;
}

- (int32_t)TLconstructorName
{
    return 0;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPhoneCallProtocol$phoneCallProtocol *protocol = [[TLPhoneCallProtocol$phoneCallProtocol alloc] init];
    NSArray *versions = metaObject->getArray((int32_t)0x4dd20b3dU);
    [protocol setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [protocol setMin_layer:metaObject->getInt32((int32_t)0xda47b9a9U)];
    [protocol setMax_layer:metaObject->getInt32((int32_t)0x721a222aU)];
    [protocol setLibrary_versions:versions != nil ? versions : [NSArray array]];
    return protocol;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}


@end

@implementation TLPhoneCallProtocol$phoneCallProtocol

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xfc878fc8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x40cd0b19U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPhoneCallProtocol$phoneCallProtocol *instance = [[TLPhoneCallProtocol$phoneCallProtocol alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setMin_layer:metaObject->getInt32((int32_t)0xda47b9a9U)];
    [instance setMax_layer:metaObject->getInt32((int32_t)0x721a222aU)];
    [instance setLibrary_versions:metaObject->getArray((int32_t)0x4dd20b3dU)];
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
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.min_layer;
        values->insert(std::make_pair((int32_t)0xda47b9a9U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.max_layer;
        values->insert(std::make_pair((int32_t)0x721a222aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.library_versions ?: @[];
        values->insert(std::make_pair((int32_t)0x4dd20b3dU, slot));
    }
}

@end
