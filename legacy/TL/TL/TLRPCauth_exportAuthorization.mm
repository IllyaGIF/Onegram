#import "TLRPCauth_exportAuthorization.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLauth_ExportedAuthorization.h"

@implementation TLRPCauth_exportAuthorization

- (int)layerVersion
{
    return 8;
}

- (int)impliedResponseSignature
{
    return (int)0xdf969c2dU;
}

- (Class)responseClass
{
    return [TLauth_ExportedAuthorization class];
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

@implementation TLRPCauth_exportAuthorization$auth_exportAuthorization

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe5bfffcdU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1fa9ee2dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCauth_exportAuthorization$auth_exportAuthorization *instance = [[TLRPCauth_exportAuthorization$auth_exportAuthorization alloc] init];
    [instance setDc_id:metaObject->getInt32((int32_t)0xae973dc4U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.dc_id;
        values->insert(std::make_pair((int32_t)0xae973dc4U, slot));
    }
}

@end
