#import "TLInputFileLocation.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"
#import "TLInputGroupCall.h"


static int64_t OGCompatUnsignedPeerId(int64_t peerId)
{
    return peerId < 0 ? (int64_t)(uint32_t)(int32_t)peerId : peerId;
}

typedef struct {
    int32_t constructor;
    int64_t value;
    bool hasPeerId;
    bool hasAccessHash;
} OGCompatPeerWireForm;

static OGCompatPeerWireForm OGCompatPeerWireFormForType(int32_t peerType, int64_t peerId)
{
    OGCompatPeerWireForm form;
    form.hasPeerId = true;
    form.hasAccessHash = true;
    switch (peerType)
    {
        case TLInputPeerPhotoSelfPeerType:
            form.constructor = (int32_t)0x7da07ec9U;
            form.value = 0;
            form.hasPeerId = false;
            form.hasAccessHash = false;
            break;
        case 2:
            form.constructor = (int32_t)0x35a95cb9U;
            form.value = llabs(peerId);
            form.hasAccessHash = false;
            break;
        case 3:
            form.constructor = (int32_t)0x27bcbbfcU;
            form.value = OGCompatUnsignedPeerId(peerId);
            break;
        default:
            form.constructor = (int32_t)0xdde8a54cU;
            form.value = OGCompatUnsignedPeerId(peerId);
            break;
    }
    return form;
}

static void OGCompatWriteThumbnailLocation(NSOutputStream *os, int64_t objectId, int64_t accessHash, NSData *fileReference, NSString *thumbSize)
{
    [os writeInt64:objectId];
    [os writeInt64:accessHash];
    [os writeBytes:fileReference ?: [NSData data]];
    [os writeString:thumbSize ?: @""];
}

@implementation TLInputFileLocation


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

@implementation TLInputFileLocation$inputFileLocation

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xdfdaabe1U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xcab26024U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputFileLocation$inputFileLocation *instance = [[TLInputFileLocation$inputFileLocation alloc] init];
    [instance setVolume_id:metaObject->getInt64((int32_t)0xdfa67416U)];
    [instance setLocal_id:metaObject->getInt32((int32_t)0x1a9ce92aU)];
    [instance setSecret:metaObject->getInt64((int32_t)0x6706b4b7U)];
    [instance setFile_reference:metaObject->getBytes((int32_t)0x8bad663cU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.volume_id;
        values->insert(std::make_pair((int32_t)0xdfa67416U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.local_id;
        values->insert(std::make_pair((int32_t)0x1a9ce92aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.secret;
        values->insert(std::make_pair((int32_t)0x6706b4b7U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.file_reference;
        values->insert(std::make_pair((int32_t)0x8bad663cU, slot));
    }
}

@end

@implementation TLInputFileLocation$inputPeerPhotoFileLocation

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x37257e99U;
}

- (int32_t)TLconstructorName
{
    return -1;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

- (void)TLserialize:(NSOutputStream *)stream
{
    OGCompatPeerWireForm form = OGCompatPeerWireFormForType(self.peer_type, self.peer_id);

    [stream writeInt32:self.big ? 1 : 0];
    [stream writeInt32:form.constructor];
    if (form.hasPeerId)
        [stream writeInt64:form.value];
    if (form.hasAccessHash)
        [stream writeInt64:self.access_hash];
    [stream writeInt64:self.photo_id];
}

@end

@implementation TLInputFileLocation$inputEncryptedFileLocation

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf5235d55U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xeabc984cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputFileLocation$inputEncryptedFileLocation *instance = [[TLInputFileLocation$inputEncryptedFileLocation alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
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
}

@end

@implementation TLInputFileLocation$inputPhotoFileLocation

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x40181ffeU;
}

- (int32_t)TLconstructorName
{
    return -1;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputFileLocation$inputPhotoFileLocation *instance = [[TLInputFileLocation$inputPhotoFileLocation alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    [instance setFile_reference:metaObject->getBytes((int32_t)0x8bad663cU)];
    [instance setThumb_size:metaObject->getString((int32_t)0x9ef60cc0U)];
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
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.file_reference ?: [NSData data];
        values->insert(std::make_pair((int32_t)0x8bad663cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.thumb_size ?: @"";
        values->insert(std::make_pair((int32_t)0x9ef60cc0U, slot));
    }
}

- (void)TLserialize:(NSOutputStream *)os
{
    OGCompatWriteThumbnailLocation(os, self.n_id, self.access_hash, self.file_reference, self.thumb_size);
}

@end

@implementation TLInputFileLocation$inputDocumentFileLocation

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xbad07584U;
}

- (int32_t)TLconstructorName
{
    return -1;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputFileLocation$inputDocumentFileLocation *instance = [[TLInputFileLocation$inputDocumentFileLocation alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    [instance setFile_reference:metaObject->getBytes((int32_t)0x8bad663cU)];
    [instance setThumb_size:metaObject->getString((int32_t)0x9ef60cc0U)];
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
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.file_reference ?: [NSData data];
        values->insert(std::make_pair((int32_t)0x8bad663cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.thumb_size ?: @"";
        values->insert(std::make_pair((int32_t)0x9ef60cc0U, slot));
    }
}

- (void)TLserialize:(NSOutputStream *)os
{
    OGCompatWriteThumbnailLocation(os, self.n_id, self.access_hash, self.file_reference, self.thumb_size);
}

@end

@implementation TLInputFileLocation$inputSecureFileLocation

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xcbc7ee28U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x0da7ad9cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputFileLocation$inputSecureFileLocation *instance = [[TLInputFileLocation$inputSecureFileLocation alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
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
}

@end

@implementation TLInputFileLocation$inputGroupCallStream

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x598a92aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x617d9209U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputFileLocation$inputGroupCallStream *instance = [[TLInputFileLocation$inputGroupCallStream alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
    [instance setTime_ms:metaObject->getInt64((int32_t)0x22770f64U)];
    [instance setScale:metaObject->getInt32((int32_t)0xf63dc96U)];
    [instance setVideo_channel:metaObject->getInt32((int32_t)0x4a41df05U)];
    [instance setVideo_quality:metaObject->getInt32((int32_t)0x18993829U)];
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
        slot.nativeObject = self.call;
        values->insert(std::make_pair((int32_t)0xd4cc3434U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.time_ms;
        values->insert(std::make_pair((int32_t)0x22770f64U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.scale;
        values->insert(std::make_pair((int32_t)0xf63dc96U, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.video_channel;
        values->insert(std::make_pair((int32_t)0x4a41df05U, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.video_quality;
        values->insert(std::make_pair((int32_t)0x18993829U, slot));
    }
}

@end
