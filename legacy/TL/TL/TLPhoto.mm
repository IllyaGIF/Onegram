#import "TLPhoto.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLGeoPoint.h"

@implementation TLPhoto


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

@implementation TLPhoto$photoEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2331b22dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa585e4bcU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPhoto$photoEmpty *instance = [[TLPhoto$photoEmpty alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end

@implementation TLPhoto$wallPhoto

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x559dc1e2U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd3b3bebcU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPhoto$wallPhoto *instance = [[TLPhoto$wallPhoto alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setCaption:metaObject->getString((int32_t)0x9bcfcf5aU)];
    [instance setGeo:metaObject->getObject((int32_t)0x3c803e05U)];
    [instance setUnread:metaObject->getBool((int32_t)0x5027354eU)];
    [instance setSizes:metaObject->getArray((int32_t)0x7b4ec65fU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.caption;
        values->insert(std::make_pair((int32_t)0x9bcfcf5aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.geo;
        values->insert(std::make_pair((int32_t)0x3c803e05U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.unread;
        values->insert(std::make_pair((int32_t)0x5027354eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.sizes;
        values->insert(std::make_pair((int32_t)0x7b4ec65fU, slot));
    }
}

@end

@implementation TLPhoto$photo

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9c477dd8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe6c52372U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPhoto$photo *instance = [[TLPhoto$photo alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    [instance setFile_reference:metaObject->getBytes((int32_t)0x8bad663cU)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setSizes:metaObject->getArray((int32_t)0x7b4ec65fU)];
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
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.file_reference;
        values->insert(std::make_pair((int32_t)0x8bad663cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.sizes;
        values->insert(std::make_pair((int32_t)0x7b4ec65fU, slot));
    }
}

@end
