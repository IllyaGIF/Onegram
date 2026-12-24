#import "TLRPCphotos_getUserPhotos.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputUser.h"
#import "TLphotos_Photos.h"

@implementation TLRPCphotos_getUserPhotos

- (int)layerVersion
{
    return 33;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLphotos_Photos class];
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

@implementation TLRPCphotos_getUserPhotos$photos_getUserPhotos

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x91cd32a8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x61d50df8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphotos_getUserPhotos$photos_getUserPhotos *instance = [[TLRPCphotos_getUserPhotos$photos_getUserPhotos alloc] init];
    [instance setUser_id:metaObject->getObject((int32_t)0xafdf4073U)];
    [instance setOffset:metaObject->getInt32((int32_t)0xfc56269U)];
    [instance setMax_id:metaObject->getInt64((int32_t)0xe2c00aceU)];
    [instance setLimit:metaObject->getInt32((int32_t)0xb8433fcaU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset;
        values->insert(std::make_pair((int32_t)0xfc56269U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.max_id;
        values->insert(std::make_pair((int32_t)0xe2c00aceU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.limit;
        values->insert(std::make_pair((int32_t)0xb8433fcaU, slot));
    }
}

@end
