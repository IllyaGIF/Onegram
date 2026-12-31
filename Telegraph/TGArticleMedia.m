#import "TGArticleMedia.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGStringUtils.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGFileUtils.h"
#import "../OnegramPlatform/OGPlatformMedia.h"

#import "TL/TLMetaScheme.h"
#import "TGAppDelegate.h"
#import "TGDocumentMediaAttachment+Telegraph.h"
#import "TGImageMediaAttachment+Telegraph.h"
#import "TGMediaOriginInfo+Telegraph.h"
#import "TGPollMediaSignals.h"
#import "TGRichMessage.h"
#import "TGTelegraph.h"

static const CGFloat TGArticleMediaPhotoSide = 1280.0f;
static const CGFloat TGArticleMediaPreviewSide = 640.0f;
static const CGFloat TGArticleMediaPhotoQuality = 0.87f;
static const NSTimeInterval TGArticleMediaUploadLifetime = 60.0 * 60.0;
static const int32_t TGArticleMediaMapZoom = 15;
static const CGSize TGArticleMediaMapSize = {600.0f, 300.0f};

@interface TGArticleMedia ()
{
    NSString *_localFileName;
    NSString *_mimeType;
    NSTimeInterval _uploadDate;
    NSData *_previewData;
}

@end

@implementation TGArticleMedia

+ (NSString *)localDirectory
{
    return [[TGAppDelegate documentsPath] stringByAppendingPathComponent:@"articledraftmedia"];
}

+ (UIImage *)image:(UIImage *)image fittedToSide:(CGFloat)side
{
    CGSize pixelSize = CGSizeMake(image.size.width * image.scale, image.size.height * image.scale);
    if (pixelSize.width < 1.0f || pixelSize.height < 1.0f)
        return nil;
    if (pixelSize.width <= side && pixelSize.height <= side && image.imageOrientation == UIImageOrientationUp)
        return image;
    CGSize fittedSize = TGFitSize(pixelSize, CGSizeMake(side, side));
    return TGScaleImageToPixelSize(image, CGSizeMake(MAX(1.0f, CGFloor(fittedSize.width)), MAX(1.0f, CGFloor(fittedSize.height))));
}

- (instancetype)initWithKind:(TGArticleMediaKind)kind
{
    self = [super init];
    if (self != nil)
        _kind = kind;
    return self;
}

+ (instancetype)mediaWithImage:(UIImage *)image
{
    UIImage *photo = [self image:image fittedToSide:TGArticleMediaPhotoSide];
    NSData *data = photo == nil ? nil : UIImageJPEGRepresentation(photo, TGArticleMediaPhotoQuality);
    if (data.length == 0)
        return nil;
    TGArticleMedia *media = [[TGArticleMedia alloc] initWithKind:TGArticleMediaKindPhoto];
    media->_localFileName = [self newLocalFileNameWithExtension:@"jpg"];
    if (![data writeToFile:[media localPath] atomically:true])
        return nil;
    media->_size = CGSizeMake(photo.size.width * photo.scale, photo.size.height * photo.scale);
    media->_previewImage = [self image:photo fittedToSide:TGArticleMediaPreviewSide];
    return media;
}

+ (instancetype)mediaWithVideoPath:(NSString *)path
{
    TGArticleMedia *media = [[TGArticleMedia alloc] initWithKind:TGArticleMediaKindVideo];
    if (![media storeFileAtPath:path extension:path.pathExtension.length != 0 ? path.pathExtension : @"mov"])
        return nil;
    UIImage *thumbnail = OGPlatformVideoThumbnailAtURL([NSURL fileURLWithPath:[media localPath]], 0.0, CGSizeZero);
    media->_previewImage = [self image:thumbnail fittedToSide:TGArticleMediaPreviewSide];
    media->_size = thumbnail == nil ? CGSizeMake(16.0f, 9.0f) : CGSizeMake(thumbnail.size.width * thumbnail.scale, thumbnail.size.height * thumbnail.scale);
    return media;
}

+ (instancetype)mediaWithFilePath:(NSString *)path fileName:(NSString *)fileName
{
    NSString *title = fileName.length != 0 ? fileName : path.lastPathComponent;
    NSString *mimeType = TGMimeTypeForFileExtension([title.pathExtension lowercaseString]);
    TGArticleMedia *media = [[TGArticleMedia alloc] initWithKind:[mimeType hasPrefix:@"audio/"] ? TGArticleMediaKindAudio : TGArticleMediaKindFile];
    if (![media storeFileAtPath:path extension:title.pathExtension])
        return nil;
    media->_mimeType = mimeType.length != 0 ? mimeType : @"application/octet-stream";
    media->_title = title;
    media->_subtitle = [TGStringUtils stringForFileSize:(int64_t)[[[NSFileManager defaultManager] attributesOfItemAtPath:[media localPath] error:NULL] fileSize]];
    return media;
}

+ (instancetype)mediaWithDocument:(TGDocumentMediaAttachment *)document
{
    if (document.documentId == 0)
        return nil;
    TGArticleMediaKind kind = TGArticleMediaKindFile;
    NSString *title = [document fileName];
    for (id attribute in document.attributes)
    {
        if (![attribute isKindOfClass:[TGDocumentAttributeAudio class]])
            continue;
        TGDocumentAttributeAudio *audio = attribute;
        kind = TGArticleMediaKindAudio;
        if (audio.title.length != 0)
            title = audio.performer.length != 0 ? [NSString stringWithFormat:@"%@ – %@", audio.performer, audio.title] : audio.title;
    }
    TGArticleMedia *media = [[TGArticleMedia alloc] initWithKind:kind];
    media->_attachment = document;
    media->_title = title;
    media->_subtitle = [TGStringUtils stringForFileSize:document.size];
    return media;
}

+ (instancetype)mediaWithLatitude:(double)latitude longitude:(double)longitude title:(NSString *)title
{
    TGArticleMedia *media = [[TGArticleMedia alloc] initWithKind:TGArticleMediaKindLocation];
    media->_latitude = latitude;
    media->_longitude = longitude;
    media->_title = title.length != 0 ? title : TGLocalized(@"Conversation.Location");
    media->_subtitle = [NSString stringWithFormat:@"%.5f, %.5f", latitude, longitude];
    return media;
}

- (instancetype)initWithCoder:(NSCoder *)decoder
{
    self = [super init];
    if (self != nil)
    {
        _kind = (TGArticleMediaKind)MAX(TGArticleMediaKindPhoto, MIN(TGArticleMediaKindLocation, [decoder decodeInt32ForKey:@"kind"]));
        _size = CGSizeMake([decoder decodeFloatForKey:@"width"], [decoder decodeFloatForKey:@"height"]);
        _title = [self stringFromDecoder:decoder key:@"title"];
        _subtitle = [self stringFromDecoder:decoder key:@"subtitle"];
        _mimeType = [self stringFromDecoder:decoder key:@"mimeType"];
        _localFileName = [[self stringFromDecoder:decoder key:@"localFileName"] lastPathComponent];
        _uploadDate = [decoder decodeDoubleForKey:@"uploadDate"];
        _latitude = [decoder decodeDoubleForKey:@"latitude"];
        _longitude = [decoder decodeDoubleForKey:@"longitude"];
        id attachment = [decoder decodeObjectForKey:@"attachment"];
        if ([attachment isKindOfClass:[TGMediaAttachment class]])
            _attachment = attachment;
        NSData *previewData = [decoder decodeObjectForKey:@"preview"];
        if ([previewData isKindOfClass:[NSData class]] && previewData.length != 0)
        {
            _previewData = previewData;
            _previewImage = [[UIImage alloc] initWithData:previewData];
        }
    }
    return self;
}

- (NSString *)stringFromDecoder:(NSCoder *)decoder key:(NSString *)key
{
    id string = [decoder decodeObjectForKey:key];
    return [string isKindOfClass:[NSString class]] ? string : nil;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInt32:(int32_t)_kind forKey:@"kind"];
    [coder encodeFloat:(float)_size.width forKey:@"width"];
    [coder encodeFloat:(float)_size.height forKey:@"height"];
    [coder encodeObject:_title forKey:@"title"];
    [coder encodeObject:_subtitle forKey:@"subtitle"];
    [coder encodeObject:_mimeType forKey:@"mimeType"];
    [coder encodeObject:_localFileName forKey:@"localFileName"];
    [coder encodeDouble:_uploadDate forKey:@"uploadDate"];
    [coder encodeDouble:_latitude forKey:@"latitude"];
    [coder encodeDouble:_longitude forKey:@"longitude"];
    [coder encodeObject:_attachment forKey:@"attachment"];
    if (_previewData == nil && _previewImage != nil)
        _previewData = UIImageJPEGRepresentation(_previewImage, TGArticleMediaPhotoQuality);
    [coder encodeObject:_previewData forKey:@"preview"];
}

+ (NSString *)newLocalFileNameWithExtension:(NSString *)extension
{
    [[NSFileManager defaultManager] createDirectoryAtPath:[self localDirectory] withIntermediateDirectories:true attributes:nil error:NULL];
    NSString *name = [NSString stringWithFormat:@"%08x%08x", (unsigned int)arc4random(), (unsigned int)arc4random()];
    return extension.length != 0 ? [name stringByAppendingPathExtension:extension] : name;
}

- (NSString *)localPath
{
    return _localFileName.length == 0 ? nil : [[TGArticleMedia localDirectory] stringByAppendingPathComponent:_localFileName];
}

- (bool)storeFileAtPath:(NSString *)path extension:(NSString *)extension
{
    if (path.length == 0)
        return false;
    _localFileName = [TGArticleMedia newLocalFileNameWithExtension:extension];
    return [[NSFileManager defaultManager] copyItemAtPath:path toPath:[self localPath] error:NULL];
}

- (void)removeLocalFile
{
    NSString *path = [self localPath];
    if (path != nil)
        [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
}

- (bool)isVisual
{
    return _kind == TGArticleMediaKindPhoto || _kind == TGArticleMediaKindVideo;
}

- (bool)isReady
{
    return _kind == TGArticleMediaKindLocation || _attachment != nil;
}

- (bool)needsUpload
{
    if (_kind == TGArticleMediaKindLocation)
        return false;
    if (_attachment == nil)
        return true;
    NSString *path = [self localPath];
    bool expired = ABS([[NSDate date] timeIntervalSince1970] - _uploadDate) > TGArticleMediaUploadLifetime;
    return expired && path != nil && [[NSFileManager defaultManager] fileExistsAtPath:path];
}

- (SSignal *)uploadedFileSignal
{
    int64_t peerId = TGTelegraphInstance.clientUserId;
    NSString *path = [self localPath];
    if (path == nil)
        return [SSignal fail:nil];
    if (_kind == TGArticleMediaKindPhoto)
    {
        UIImage *image = [[UIImage alloc] initWithContentsOfFile:path];
        return image == nil ? [SSignal fail:nil] : [TGPollMediaSignals uploadedPhotoWithImage:image peerId:peerId accessHash:0];
    }
    if (_kind == TGArticleMediaKindVideo)
        return [TGPollMediaSignals uploadedVideoWithPath:path peerId:peerId accessHash:0];
    return [TGPollMediaSignals uploadedDocumentWithPath:path fileName:_title mimeType:_mimeType peerId:peerId accessHash:0];
}

- (TGMediaAttachment *)attachmentWithUploadedMedia:(TGPollAttachedMedia *)uploadedMedia
{
    TLMessageMedia *media = uploadedMedia.telegraphMedia;
    if ([media isKindOfClass:[TLMessageMedia$messageMediaPhotoMeta class]])
    {
        TLPhoto *photoDesc = ((TLMessageMedia$messageMediaPhotoMeta *)media).photo;
        TGImageMediaAttachment *photo = [[TGImageMediaAttachment alloc] initWithTelegraphDesc:photoDesc];
        photo.originInfo = [TGMediaOriginInfo mediaOriginInfoForPhoto:photoDesc];
        return photo.imageId == 0 ? nil : photo;
    }
    if ([media isKindOfClass:[TLMessageMedia$messageMediaDocumentMeta class]])
    {
        TLDocument *documentDesc = ((TLMessageMedia$messageMediaDocumentMeta *)media).document;
        TGDocumentMediaAttachment *document = [[TGDocumentMediaAttachment alloc] initWithTelegraphDocumentDesc:documentDesc];
        document.originInfo = [TGMediaOriginInfo mediaOriginInfoForDocument:documentDesc];
        return document.documentId == 0 ? nil : document;
    }
    return nil;
}

- (SSignal *)upload
{
    _attachment = nil;
    _failed = false;
    _progress = 0.0f;
    return [[[self uploadedFileSignal] deliverOn:[SQueue mainQueue]] mapToSignal:^SSignal *(id next)
    {
        if ([next isKindOfClass:[NSNumber class]])
        {
            _progress = [next floatValue];
            return [SSignal single:self];
        }
        _attachment = [next isKindOfClass:[TGPollAttachedMedia class]] ? [self attachmentWithUploadedMedia:next] : nil;
        if (_attachment == nil)
            return [SSignal fail:nil];
        _uploadDate = [[NSDate date] timeIntervalSince1970];
        return [SSignal single:self];
    }];
}

- (TGRichMessageBlock *)richBlockWithSpoiler:(bool)spoiler
{
    static const TGRichMessageBlockKind kinds[] = {TGRichMessageBlockKindPhoto, TGRichMessageBlockKindVideo, TGRichMessageBlockKindDocument, TGRichMessageBlockKindAudio, TGRichMessageBlockKindMap};
    TGRichMessageBlock *block = [[TGRichMessageBlock alloc] initWithKind:kinds[_kind]];
    if (_kind == TGArticleMediaKindLocation)
    {
        block.latitude = _latitude;
        block.longitude = _longitude;
        block.zoom = TGArticleMediaMapZoom;
        block.size = TGArticleMediaMapSize;
        return block;
    }
    if ([_attachment isKindOfClass:[TGImageMediaAttachment class]])
        block.identifier = ((TGImageMediaAttachment *)_attachment).imageId;
    else
        block.identifier = ((TGDocumentMediaAttachment *)_attachment).documentId;
    if (spoiler && _kind == TGArticleMediaKindPhoto)
        block.flags = TGRichMessageBlockFlagPhotoSpoiler;
    else if (spoiler && _kind == TGArticleMediaKindVideo)
        block.flags = TGRichMessageBlockFlagVideoSpoiler;
    return block;
}

@end
