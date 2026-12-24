#import "TLInputMedia.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputGeoPoint.h"
#import "TLInputPhoto.h"
#import "TLInputDocument.h"
#import "TLInputFile.h"
#import "TLInputGame.h"

@implementation TLInputMedia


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

@implementation TLInputMedia$inputMediaEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9664f57fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb1217c38U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputMedia$inputMediaEmpty *instance = [[TLInputMedia$inputMediaEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLInputMedia$inputMediaGeoPoint

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf9c44144U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x222d34baU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputMedia$inputMediaGeoPoint *instance = [[TLInputMedia$inputMediaGeoPoint alloc] init];
    [instance setGeo_point:metaObject->getObject((int32_t)0xa4670371U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.geo_point;
        values->insert(std::make_pair((int32_t)0xa4670371U, slot));
    }
}

@end

@implementation TLInputMedia$inputMediaContact

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf8ab7dfbU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xcfb05079U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputMedia$inputMediaContact *instance = [[TLInputMedia$inputMediaContact alloc] init];
    [instance setPhone_number:metaObject->getString((int32_t)0xaecb6c79U)];
    [instance setFirst_name:metaObject->getString((int32_t)0xa604f05dU)];
    [instance setLast_name:metaObject->getString((int32_t)0x10662e0eU)];
    [instance setVcard:metaObject->getString((int32_t)0x5116b203U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.phone_number;
        values->insert(std::make_pair((int32_t)0xaecb6c79U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.first_name;
        values->insert(std::make_pair((int32_t)0xa604f05dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.last_name;
        values->insert(std::make_pair((int32_t)0x10662e0eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.vcard;
        values->insert(std::make_pair((int32_t)0x5116b203U, slot));
    }
}

@end

@implementation TLInputMedia$inputMediaPhotoMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe9bfb4f3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x813364f2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputMedia$inputMediaPhotoMeta *instance = [[TLInputMedia$inputMediaPhotoMeta alloc] init];
    [instance setN_id:metaObject->getObject((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end

@implementation TLInputMedia$inputMediaGifExternal

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4843b0fdU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x80fe5c41U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputMedia$inputMediaGifExternal *instance = [[TLInputMedia$inputMediaGifExternal alloc] init];
    [instance setUrl:metaObject->getString((int32_t)0xeaf7861eU)];
    [instance setQ:metaObject->getString((int32_t)0xcd45cb1cU)];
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
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.q;
        values->insert(std::make_pair((int32_t)0xcd45cb1cU, slot));
    }
}

@end

@implementation TLInputMedia$inputMediaDocumentMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x23ab23d2U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe8c5765aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputMedia$inputMediaDocumentMeta *instance = [[TLInputMedia$inputMediaDocumentMeta alloc] init];
    [instance setN_id:metaObject->getObject((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end

@implementation TLInputMedia$inputMediaPhotoExternalMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3b7c62beU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x37524dc0U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputMedia$inputMediaPhotoExternalMeta *instance = [[TLInputMedia$inputMediaPhotoExternalMeta alloc] init];
    [instance setUrl:metaObject->getString((int32_t)0xeaf7861eU)];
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
}

@end

@implementation TLInputMedia$inputMediaDocumentExternalMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7477f92cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb14ffa16U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputMedia$inputMediaDocumentExternalMeta *instance = [[TLInputMedia$inputMediaDocumentExternalMeta alloc] init];
    [instance setUrl:metaObject->getObject((int32_t)0xeaf7861eU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.url;
        values->insert(std::make_pair((int32_t)0xeaf7861eU, slot));
    }
}

@end

@implementation TLInputMedia$inputMediaGame

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd33f43f3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb4710a06U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputMedia$inputMediaGame *instance = [[TLInputMedia$inputMediaGame alloc] init];
    [instance setN_id:metaObject->getObject((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end

@implementation TLInputMedia$inputMediaUploadedPhotoMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1e287d04U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xcc1a5a1fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputMedia$inputMediaUploadedPhotoMeta *instance = [[TLInputMedia$inputMediaUploadedPhotoMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setFile:metaObject->getObject((int32_t)0x3187ec9U)];
    [instance setStickers:metaObject->getArray((int32_t)0x6863de1aU)];
    [instance setTtl_seconds:metaObject->getInt32((int32_t)0x401ae035U)];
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
        slot.nativeObject = self.file;
        values->insert(std::make_pair((int32_t)0x3187ec9U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.stickers;
        values->insert(std::make_pair((int32_t)0x6863de1aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.ttl_seconds;
        values->insert(std::make_pair((int32_t)0x401ae035U, slot));
    }
}

@end

@implementation TLInputMedia$inputMediaUploadedDocumentMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf285c726U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf6ef5e25U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputMedia$inputMediaUploadedDocumentMeta *instance = [[TLInputMedia$inputMediaUploadedDocumentMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setFile:metaObject->getObject((int32_t)0x3187ec9U)];
    [instance setThumb:metaObject->getObject((int32_t)0x712c4d9U)];
    [instance setMime_type:metaObject->getString((int32_t)0xcd8e470bU)];
    [instance setAttributes:metaObject->getArray((int32_t)0xb339a07aU)];
    [instance setStickers:metaObject->getArray((int32_t)0x6863de1aU)];
    [instance setTtl_seconds:metaObject->getInt32((int32_t)0x401ae035U)];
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
        slot.nativeObject = self.file;
        values->insert(std::make_pair((int32_t)0x3187ec9U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.thumb;
        values->insert(std::make_pair((int32_t)0x712c4d9U, slot));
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.stickers;
        values->insert(std::make_pair((int32_t)0x6863de1aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.ttl_seconds;
        values->insert(std::make_pair((int32_t)0x401ae035U, slot));
    }
}

@end

@implementation TLInputMedia$inputMediaGeoLive

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x971fa843U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8ab41d1eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputMedia$inputMediaGeoLive *instance = [[TLInputMedia$inputMediaGeoLive alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setGeo_point:metaObject->getObject((int32_t)0xa4670371U)];
    [instance setHeading:metaObject->getInt32((int32_t)0x98065780U)];
    [instance setPeriod:metaObject->getInt32((int32_t)0xc19ffb71U)];
    [instance setProximity_notification_radius:metaObject->getInt32((int32_t)0x68478afcU)];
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
        slot.nativeObject = self.geo_point;
        values->insert(std::make_pair((int32_t)0xa4670371U, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.heading;
        values->insert(std::make_pair((int32_t)0x98065780U, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.period;
        values->insert(std::make_pair((int32_t)0xc19ffb71U, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.proximity_notification_radius;
        values->insert(std::make_pair((int32_t)0x68478afcU, slot));
    }
}

@end

@implementation TLInputMedia$inputMediaVenue

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc13d1c11U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xaad6ab5bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputMedia$inputMediaVenue *instance = [[TLInputMedia$inputMediaVenue alloc] init];
    [instance setGeo_point:metaObject->getObject((int32_t)0xa4670371U)];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
    [instance setAddress:metaObject->getString((int32_t)0x1a893feaU)];
    [instance setProvider:metaObject->getString((int32_t)0x49eaf8edU)];
    [instance setVenue_id:metaObject->getString((int32_t)0x8aaa3ed3U)];
    [instance setVenue_type:metaObject->getString((int32_t)0x345205b8U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.geo_point;
        values->insert(std::make_pair((int32_t)0xa4670371U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.address;
        values->insert(std::make_pair((int32_t)0x1a893feaU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.provider;
        values->insert(std::make_pair((int32_t)0x49eaf8edU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.venue_id;
        values->insert(std::make_pair((int32_t)0x8aaa3ed3U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.venue_type;
        values->insert(std::make_pair((int32_t)0x345205b8U, slot));
    }
}

@end
