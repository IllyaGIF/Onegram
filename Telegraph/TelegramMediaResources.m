#import "TelegramMediaResources.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGStringUtils.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMediaOriginInfo.h"

#import "TL/TLMetaScheme.h"

static NSData *OGCompatEffectiveFileReference(TGMediaOriginInfo *originInfo, NSData *storedReference)
{
    NSData *originReference = [originInfo fileReference];
    return originReference.length != 0 ? originReference : (storedReference ?: [NSData data]);
}

@interface OGCompatResourceIdBase : NSObject <NSCopying>

@end

@implementation OGCompatResourceIdBase

- (instancetype)copyWithZone:(NSZone *)__unused zone {
    return self;
}

@end

@interface OGCompatThumbResourceId : OGCompatResourceIdBase

@property (nonatomic, readonly) int64_t mediaId;
@property (nonatomic, strong, readonly) NSString *sizeTag;

- (instancetype)initWithMediaId:(int64_t)mediaId sizeTag:(NSString *)sizeTag;

@end

@implementation OGCompatThumbResourceId

- (instancetype)initWithMediaId:(int64_t)mediaId sizeTag:(NSString *)sizeTag {
    self = [super init];
    if (self != nil) {
        _sizeTag = sizeTag;
        _mediaId = mediaId;
    }
    return self;
}

- (NSUInteger)hash {
    return _sizeTag.hash ^ _mediaId;
}

- (BOOL)isEqual:(id)object {
    if (![object isMemberOfClass:[self class]])
        return NO;
    OGCompatThumbResourceId *other = object;
    return TGObjectCompare(_sizeTag, other->_sizeTag) && _mediaId == other->_mediaId;
}

@end

@interface CloudFileMediaResourceId : OGCompatResourceIdBase <MediaResourceId>

@property (nonatomic, readonly) int32_t datacenterId;
@property (nonatomic, readonly) int64_t volumeId;
@property (nonatomic, readonly) int32_t localId;
@property (nonatomic, readonly) int64_t secret;

@end

@implementation CloudFileMediaResourceId

- (instancetype)initWithDatacenterId:(int32_t)datacenterId volumeId:(int64_t)volumeId localId:(int32_t)localId secret:(int64_t)secret {
    self = [super init];
    if (self != nil) {
        _datacenterId = datacenterId;
        _volumeId = volumeId;
        _localId = localId;
        _secret = secret;
    }
    return self;
}

- (NSUInteger)hash {
    return _volumeId ^ _localId;
}

- (BOOL)isEqual:(id)object {
    if (![object isKindOfClass:[CloudFileMediaResourceId class]])
        return NO;
    CloudFileMediaResourceId *other = object;
    return _datacenterId == other->_datacenterId && _volumeId == other->_volumeId && _localId == other->_localId && _secret == other->_secret;
}

- (NSString *)uniqueId {
    return [[NSString alloc] initWithFormat:@"telegram-cloud-file-%d-%lld-%d-%lld", _datacenterId, _volumeId, _localId, _secret];
}

@end

@implementation CloudFileMediaResource

- (instancetype)initWithDatacenterId:(int32_t)datacenterId volumeId:(int64_t)volumeId localId:(int32_t)localId secret:(int64_t)secret size:(NSNumber *)size legacyCacheUrl:(NSString *)legacyCacheUrl legacyCachePath:(NSString *)legacyCachePath mediaType:(id)mediaType originInfo:(TGMediaOriginInfo *)originInfo identifier:(int64_t)identifier {
    self = [super init];
    if (self != nil) {
        _datacenterId = datacenterId;
        _volumeId = volumeId;
        _localId = localId;
        _secret = secret;
        _legacyCacheUrl = legacyCacheUrl;
        _legacyCachePath = legacyCachePath;
        _size = size;
        _mediaType = mediaType;
        _originInfo = originInfo;
        _identifier = identifier;
    }
    return self;
}

- (BOOL)isEqual:(id)object {
    if (![object isKindOfClass:[CloudFileMediaResource class]])
        return NO;
    CloudFileMediaResource *other = object;
    return _datacenterId == other->_datacenterId && _volumeId == other->_volumeId && _localId == other->_localId && _secret == other->_secret;
}

- (id<MediaResourceId>)resourceId {
    return [[CloudFileMediaResourceId alloc] initWithDatacenterId:_datacenterId volumeId:_volumeId localId:_localId secret:_secret];
}

- (TLInputFileLocation *)apiInputLocation {
    TLInputFileLocation$inputFileLocation *location = [[TLInputFileLocation$inputFileLocation alloc] init];
    location.volume_id = _volumeId;
    location.local_id = _localId;
    location.secret = _secret;
    location.file_reference = [_originInfo fileReferenceForVolumeId:_volumeId localId:_localId];
    return location;
}

@end

@interface OGCompatPhotoResourceId : OGCompatThumbResourceId <MediaResourceId>

@end

@implementation OGCompatPhotoResourceId

- (NSString *)uniqueId {
    return [NSString stringWithFormat:@"telegram-cloud-photo-%lld-%@", self.mediaId, self.sizeTag ?: @""];
}

@end

@interface CloudThumbSizedResource ()

- (NSString *)thumbSizeOrEmpty;
- (NSData *)effectiveFileReference;

@end

@implementation CloudThumbSizedResource

- (instancetype)initWithDatacenterId:(int32_t)datacenterId mediaId:(int64_t)mediaId accessHash:(int64_t)accessHash fileReference:(NSData *)fileReference thumbSize:(NSString *)sizeName byteSize:(NSNumber *)byteSize mediaType:(id)mediaType origin:(TGMediaOriginInfo *)origin resourceIdentifier:(int64_t)resourceIdentifier {
    self = [super init];
    if (self != nil) {
        _datacenterId = datacenterId;
        _fileId = mediaId;
        _accessHash = accessHash;
        _fileReference = fileReference;
        _thumbSize = sizeName;
        _size = byteSize;
        _mediaType = mediaType;
        _originInfo = origin;
        _identifier = resourceIdentifier;
    }
    return self;
}

- (BOOL)isEqual:(id)object {
    if (![object isMemberOfClass:[self class]])
        return NO;
    CloudThumbSizedResource *other = object;
    return TGObjectCompare(_thumbSize, other->_thumbSize) && _fileId == other->_fileId && _accessHash == other->_accessHash && _datacenterId == other->_datacenterId;
}

- (NSString *)thumbSizeOrEmpty {
    return _thumbSize ?: @"";
}

- (NSData *)effectiveFileReference {
    return OGCompatEffectiveFileReference(_originInfo, _fileReference);
}

@end

@implementation CloudPhotoSizeResource

- (id<MediaResourceId>)resourceId {
    return [[OGCompatPhotoResourceId alloc] initWithMediaId:self.fileId sizeTag:self.thumbSize];
}

- (TLInputFileLocation *)apiInputLocation {
    TLInputFileLocation$inputPhotoFileLocation *location = [TLInputFileLocation$inputPhotoFileLocation new];
    location.n_id = self.fileId;
    location.access_hash = self.accessHash;
    location.file_reference = [self effectiveFileReference];
    location.thumb_size = [self thumbSizeOrEmpty];
    return location;
}

@end

@interface OGCompatPeerPictureResourceId : OGCompatResourceIdBase <MediaResourceId>

@property (nonatomic, readonly) int64_t ownerId;
@property (nonatomic, readonly) int64_t pictureId;
@property (nonatomic, readonly) bool isLarge;

@end

@implementation OGCompatPeerPictureResourceId

- (instancetype)initWithOwnerId:(int64_t)ownerId pictureId:(int64_t)pictureId isLarge:(bool)isLarge {
    self = [super init];
    if (self != nil) {
        _isLarge = isLarge;
        _pictureId = pictureId;
        _ownerId = ownerId;
    }
    return self;
}

- (NSUInteger)hash {
    return (_isLarge ? 1 : 0) ^ _pictureId ^ _ownerId;
}

- (BOOL)isEqual:(id)object {
    if (![object isKindOfClass:[OGCompatPeerPictureResourceId class]])
        return NO;
    OGCompatPeerPictureResourceId *other = object;
    return _isLarge == other->_isLarge && _pictureId == other->_pictureId && _ownerId == other->_ownerId;
}

- (NSString *)uniqueId {
    return [NSString stringWithFormat:@"telegram-peer-photo-%lld-%lld-%d", _ownerId, _pictureId, _isLarge ? 1 : 0];
}

@end

@implementation CloudPeerAvatarResource

- (instancetype)initWithDatacenterId:(int32_t)datacenterId ownerId:(int64_t)ownerId ownerAccessHash:(int64_t)ownerAccessHash pictureId:(int64_t)pictureId ownerKind:(int32_t)ownerKind isLarge:(bool)isLarge mediaType:(id)mediaType resourceIdentifier:(int64_t)resourceIdentifier {
    self = [super init];
    if (self != nil) {
        _datacenterId = datacenterId;
        _peerId = ownerId;
        _accessHash = ownerAccessHash;
        _photoId = pictureId;
        _peerType = ownerKind;
        _big = isLarge;
        _mediaType = mediaType;
        _identifier = resourceIdentifier;
    }
    return self;
}

- (BOOL)isEqual:(id)object {
    if (![object isKindOfClass:[CloudPeerAvatarResource class]])
        return NO;
    CloudPeerAvatarResource *other = object;
    return _big == other->_big && _photoId == other->_photoId && _peerId == other->_peerId;
}

- (id<MediaResourceId>)resourceId {
    return [[OGCompatPeerPictureResourceId alloc] initWithOwnerId:_peerId pictureId:_photoId isLarge:_big];
}

- (TLInputFileLocation *)apiInputLocation {
    TLInputFileLocation$inputPeerPhotoFileLocation *avatar = [[TLInputFileLocation$inputPeerPhotoFileLocation alloc] init];
    avatar.peer_id = _peerId;
    avatar.peer_type = _peerType;
    avatar.access_hash = _accessHash;
    avatar.photo_id = _photoId;
    avatar.big = _big;
    return avatar;
}

@end

@interface OGCompatDocumentResourceId : OGCompatThumbResourceId <MediaResourceId>

@end

@implementation OGCompatDocumentResourceId

- (NSString *)uniqueId {
    return [NSString stringWithFormat:@"telegram-cloud-document-%lld-%@", self.mediaId, self.sizeTag ?: @""];
}

@end

@implementation CloudDocumentMediaResource

- (id<MediaResourceId>)resourceId {
    return [[OGCompatDocumentResourceId alloc] initWithMediaId:self.fileId sizeTag:self.thumbSize];
}

- (TLInputFileLocation *)apiInputLocation {
    TLInputFileLocation$inputDocumentFileLocation *location = [TLInputFileLocation$inputDocumentFileLocation new];
    location.n_id = self.fileId;
    location.access_hash = self.accessHash;
    location.file_reference = [self effectiveFileReference];
    location.thumb_size = [self thumbSizeOrEmpty];
    return location;
}

@end

@interface CloudSecureMediaResourceId : OGCompatResourceIdBase <MediaResourceId>

@property (nonatomic, readonly) NSString *fileHash;
@property (nonatomic, readonly) int64_t fileId;
@property (nonatomic, readonly) bool thumbnail;

@end

@implementation CloudSecureMediaResourceId

- (instancetype)initWithFileHash:(NSString *)fileHash fileId:(int64_t)fileId thumbnail:(bool)thumbnail {
    self = [super init];
    if (self != nil) {
        _fileHash = fileHash;
        _fileId = fileId;
        _thumbnail = thumbnail;
    }
    return self;
}

- (NSUInteger)hash {
    return _fileHash.hash;
}

- (BOOL)isEqual:(id)object {
    if (![object isKindOfClass:[CloudSecureMediaResourceId class]])
        return NO;
    CloudSecureMediaResourceId *other = object;
    return TGObjectCompare(_fileHash, other->_fileHash) && _thumbnail == other->_thumbnail;
}

- (NSString *)uniqueId {
    NSString *uniqueId = [[NSString alloc] initWithFormat:@"telegram-secure-document-%@", _fileHash];
    if (_thumbnail)
        uniqueId = [uniqueId stringByAppendingString:@"-thumb"];
    return uniqueId;
}

@end

@implementation CloudSecureMediaResource

- (instancetype)initWithDatacenterId:(int32_t)datacenterId fileId:(int64_t)fileId accessHash:(int64_t)accessHash size:(NSNumber *)size fileHash:(NSData *)fileHash thumbnail:(bool)thumbnail mediaType:(id)mediaType {
    self = [super init];
    if (self != nil) {
        _datacenterId = datacenterId;
        _fileId = fileId;
        _accessHash = accessHash;
        _size = size;
        _fileHash = fileHash;
        _thumbnail = thumbnail;
        _mediaType = mediaType;
    }
    return self;
}

- (BOOL)isEqual:(id)object {
    if (![object isKindOfClass:[CloudSecureMediaResource class]])
        return NO;
    CloudSecureMediaResource *other = object;
    return [_fileHash isEqual:other->_fileHash] && _thumbnail == other->_thumbnail;
}

- (id<MediaResourceId>)resourceId {
    return [[CloudSecureMediaResourceId alloc] initWithFileHash:[_fileHash stringByEncodingInHex] fileId:_fileId thumbnail:_thumbnail];
}

- (TLInputFileLocation *)apiInputLocation {
    if (_thumbnail)
        return nil;
    TLInputFileLocation$inputSecureFileLocation *location = [[TLInputFileLocation$inputSecureFileLocation alloc] init];
    location.n_id = _fileId;
    location.access_hash = _accessHash;
    return location;
}

@end
