#import "TGPollMediaSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGFileUtils.h"
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#endif
#import "../OnegramPlatform/OGPlatformMedia.h"
#import <libkern/OSAtomic.h>

#import "TL/TLMetaScheme.h"
#import "TLInputMediaUploadedPhoto.h"
#import "TLInputMediaUploadedDocument.h"
#import "TGTelegraph.h"
#import "TGTelegramNetworking.h"
#import "TGPollMediaAttachment+Telegraph.h"
#import "TGSharedPhotoSignals.h"
#import "TGSharedVideoSignals.h"

static const CGFloat TGPollMediaPhotoMaximumSide = 1280.0f;
static const CGFloat TGPollMediaPreviewSide = 160.0f;
static const CGFloat TGPollMediaPhotoQuality = 0.87f;
static const CGFloat TGPollMediaThumbnailQuality = 0.6f;

static uint64_t TGPollMovieReadInteger(const uint8_t *bytes, NSUInteger length)
{
    uint64_t value = 0;
    for (NSUInteger index = 0; index < length; index++)
        value = (value << 8) | bytes[index];
    return value;
}

static bool TGPollMovieFindBox(NSData *data, NSUInteger start, NSUInteger end, const char *type, NSUInteger offset, NSUInteger *payloadStart, NSUInteger *payloadEnd)
{
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    NSUInteger position = MAX(start, offset);
    while (position + 8 <= end)
    {
        uint64_t size = TGPollMovieReadInteger(bytes + position, 4);
        NSUInteger headerSize = 8;
        if (size == 1)
        {
            if (position + 16 > end)
                return false;
            size = TGPollMovieReadInteger(bytes + position + 8, 8);
            headerSize = 16;
        }
        else if (size == 0)
            size = end - position;
        if (size < headerSize || size > end - position)
            return false;
        if (memcmp(bytes + position + 4, type, 4) == 0)
        {
            *payloadStart = position + headerSize;
            *payloadEnd = position + (NSUInteger)size;
            return true;
        }
        position += (NSUInteger)size;
    }
    return false;
}

static void TGPollMovieReadInfo(NSString *path, NSTimeInterval *duration, CGSize *dimensions)
{
    NSData *data = path == nil ? nil : [[NSData alloc] initWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
    NSUInteger moovStart = 0;
    NSUInteger moovEnd = 0;
    if (data.length < 16 || !TGPollMovieFindBox(data, 0, data.length, "moov", 0, &moovStart, &moovEnd))
        return;
    const uint8_t *bytes = (const uint8_t *)data.bytes;

    NSUInteger boxStart = 0;
    NSUInteger boxEnd = 0;
    if (TGPollMovieFindBox(data, moovStart, moovEnd, "mvhd", 0, &boxStart, &boxEnd) && boxEnd - boxStart >= 20)
    {
        bool extended = bytes[boxStart] == 1 && boxEnd - boxStart >= 32;
        uint64_t timescale = TGPollMovieReadInteger(bytes + boxStart + (extended ? 20 : 12), 4);
        uint64_t length = TGPollMovieReadInteger(bytes + boxStart + (extended ? 24 : 16), extended ? 8 : 4);
        if (timescale != 0)
            *duration = (NSTimeInterval)length / (NSTimeInterval)timescale;
    }

    NSUInteger trackOffset = moovStart;
    NSUInteger trackStart = 0;
    NSUInteger trackEnd = 0;
    while (TGPollMovieFindBox(data, moovStart, moovEnd, "trak", trackOffset, &trackStart, &trackEnd))
    {
        trackOffset = trackEnd;
        if (!TGPollMovieFindBox(data, trackStart, trackEnd, "tkhd", 0, &boxStart, &boxEnd))
            continue;
        NSUInteger sizeOffset = bytes[boxStart] == 1 ? 88 : 76;
        if (boxEnd - boxStart < sizeOffset + 8)
            continue;
        CGFloat width = (CGFloat)(TGPollMovieReadInteger(bytes + boxStart + sizeOffset, 4) >> 16);
        CGFloat height = (CGFloat)(TGPollMovieReadInteger(bytes + boxStart + sizeOffset + 4, 4) >> 16);
        if (width >= 1.0f && height >= 1.0f)
        {
            *dimensions = CGSizeMake(width, height);
            break;
        }
    }
}

@implementation TGPollAttachedMedia

- (instancetype)initWithAttachment:(TGMediaAttachment *)attachment inputMedia:(TLInputMedia *)inputMedia previewImage:(UIImage *)previewImage
{
    self = [super init];
    if (self != nil)
    {
        _attachment = attachment;
        _inputMedia = inputMedia;
        _previewImage = previewImage;
    }
    return self;
}

@end

@interface TGPollMediaUploadWatcher : NSObject <ASWatcher>
{
    SSubscriber *_subscriber;
}

@property (nonatomic, strong, readonly) ASHandle *actionHandle;

- (instancetype)initWithSubscriber:(SSubscriber *)subscriber;
- (void)startWithOptions:(NSDictionary *)options;
- (void)cancel;

@end

@implementation TGPollMediaUploadWatcher

- (instancetype)initWithSubscriber:(SSubscriber *)subscriber
{
    self = [super init];
    if (self != nil)
    {
        _actionHandle = [[ASHandle alloc] initWithDelegate:self];
        _subscriber = subscriber;
    }
    return self;
}

- (void)dealloc
{
    [self cancel];
}

- (void)startWithOptions:(NSDictionary *)options
{
    static int32_t uploadIndex = 0;
    [ActionStageInstance() requestActor:[[NSString alloc] initWithFormat:@"/tg/upload/(%dpollMediaUpload)", (int)OSAtomicIncrement32(&uploadIndex)] options:options watcher:self];
}

- (void)cancel
{
    [_actionHandle reset];
    [ActionStageInstance() removeWatcher:self];
}

- (void)actorCompleted:(int)status path:(NSString *)__unused path result:(id)result
{
    id file = status == ASStatusSuccess ? result[@"file"] : nil;
    if (file != nil)
    {
        [_subscriber putNext:file];
        [_subscriber putCompletion];
    }
    else
        [_subscriber putError:nil];
}

- (void)actorReportedProgress:(NSString *)__unused path progress:(float)progress
{
    [_subscriber putNext:@(progress)];
}

@end

@implementation TGPollMediaSignals

+ (SSignal *)uploadedFileWithOptions:(NSDictionary *)options
{
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        TGPollMediaUploadWatcher *watcher = [[TGPollMediaUploadWatcher alloc] initWithSubscriber:subscriber];
        [watcher startWithOptions:options];
        return [[SBlockDisposable alloc] initWithBlock:^
        {
            [watcher cancel];
        }];
    }];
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

+ (void)storeThumbnail:(UIImage *)image forAttachment:(TGMediaAttachment *)attachment
{
    NSString *directory = nil;
    NSString *fileName = nil;
    if ([attachment isKindOfClass:[TGImageMediaAttachment class]])
    {
        directory = [TGSharedPhotoSignals pathForPhotoDirectory:(TGImageMediaAttachment *)attachment];
        fileName = @"image-thumb.jpg";
    }
    else if ([attachment isKindOfClass:[TGVideoMediaAttachment class]])
    {
        directory = [TGSharedVideoSignals pathForVideoDirectory:(TGVideoMediaAttachment *)attachment];
        fileName = @"video-thumb.jpg";
    }
    NSData *data = image != nil && directory.length != 0 ? UIImageJPEGRepresentation(image, TGPollMediaThumbnailQuality) : nil;
    if (data.length == 0)
        return;
    [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:true attributes:nil error:NULL];
    NSString *path = [directory stringByAppendingPathComponent:fileName];
    if (![[NSFileManager defaultManager] fileExistsAtPath:path])
        [data writeToFile:path atomically:true];
}

+ (TLInputMedia *)inputMediaWithTelegraphMedia:(TLMessageMedia *)media
{
    if ([media isKindOfClass:[TLMessageMedia$messageMediaPhotoMeta class]])
    {
        TLPhoto$photo *photo = (TLPhoto$photo *)((TLMessageMedia$messageMediaPhotoMeta *)media).photo;
        if (![photo isKindOfClass:[TLPhoto$photo class]])
            return nil;
        TLInputPhoto$inputPhoto *inputPhoto = [[TLInputPhoto$inputPhoto alloc] init];
        inputPhoto.n_id = photo.n_id;
        inputPhoto.access_hash = photo.access_hash;
        inputPhoto.file_reference = photo.file_reference;
        TLInputMediaPhoto *inputMedia = [[TLInputMediaPhoto alloc] init];
        inputMedia.n_id = inputPhoto;
        return inputMedia;
    }
    if ([media isKindOfClass:[TLMessageMedia$messageMediaDocumentMeta class]])
    {
        TLDocument$document *document = (TLDocument$document *)((TLMessageMedia$messageMediaDocumentMeta *)media).document;
        if (![document isKindOfClass:[TLDocument$document class]])
            return nil;
        TLInputDocument$inputDocument *inputDocument = [[TLInputDocument$inputDocument alloc] init];
        inputDocument.n_id = document.n_id;
        inputDocument.access_hash = document.access_hash;
        inputDocument.file_reference = document.file_reference;
        TLInputMediaDocument *inputMedia = [[TLInputMediaDocument alloc] init];
        inputMedia.n_id = inputDocument;
        return inputMedia;
    }
    return nil;
}

+ (SSignal *)attachedMediaWithUploadedMedia:(TLInputMedia *)uploadedMedia previewImage:(UIImage *)previewImage peerId:(int64_t)peerId accessHash:(int64_t)accessHash
{
    TLRPCmessages_uploadMedia$messages_uploadMedia *request = [[TLRPCmessages_uploadMedia$messages_uploadMedia alloc] init];
    request.peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    request.media = uploadedMedia;
    return [[[TGTelegramNetworking instance] requestSignal:request] mapToSignal:^SSignal *(TLMessageMedia *result)
    {
        TLInputMedia *inputMedia = [self inputMediaWithTelegraphMedia:result];
        TGMediaAttachment *attachment = [TGPollMediaAttachment pollMediaWithTelegraphMedia:result];
        if (inputMedia == nil || attachment == nil)
            return [SSignal fail:nil];
        [self storeThumbnail:previewImage forAttachment:attachment];
        TGPollAttachedMedia *attachedMedia = [[TGPollAttachedMedia alloc] initWithAttachment:attachment inputMedia:inputMedia previewImage:previewImage];
        attachedMedia.telegraphMedia = result;
        return [SSignal single:attachedMedia];
    }];
}

+ (SSignal *)uploadedPhotoWithImage:(UIImage *)image peerId:(int64_t)peerId accessHash:(int64_t)accessHash
{
    return [[SSignal defer:^SSignal *
    {
        UIImage *scaledImage = [self image:image fittedToSide:TGPollMediaPhotoMaximumSide];
        NSData *data = scaledImage != nil ? UIImageJPEGRepresentation(scaledImage, TGPollMediaPhotoQuality) : nil;
        if (data.length == 0)
            return [SSignal fail:nil];
        UIImage *previewImage = [self image:scaledImage fittedToSide:TGPollMediaPreviewSide];
        return [[self uploadedFileWithOptions:@{@"data": data, @"mediaTypeTag": @(TGNetworkMediaTypeTagImage)}] mapToSignal:^SSignal *(id next)
        {
            if ([next isKindOfClass:[NSNumber class]])
                return [SSignal single:next];
            TLInputMediaUploadedPhoto *uploadedPhoto = [[TLInputMediaUploadedPhoto alloc] init];
            uploadedPhoto.file = next;
            return [self attachedMediaWithUploadedMedia:uploadedPhoto previewImage:previewImage peerId:peerId accessHash:accessHash];
        }];
    }] startOn:[SQueue concurrentDefaultQueue]];
}

+ (SSignal *)preparedVideoWithPath:(NSString *)path
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if (iosMajorVersion() >= 4)
    {
        return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
        {
            AVURLAsset *asset = [[AVURLAsset alloc] initWithURL:[NSURL fileURLWithPath:path] options:nil];
            NSArray *tracks = [asset tracksWithMediaType:AVMediaTypeVideo];
            if (tracks.count == 0)
            {
                [subscriber putError:nil];
                return nil;
            }
            AVAssetTrack *track = [tracks objectAtIndex:0];
            CGSize naturalSize = track.naturalSize;
            CGSize dimensions = CGRectApplyAffineTransform(CGRectMake(0.0f, 0.0f, naturalSize.width, naturalSize.height), track.preferredTransform).size;
            dimensions = CGSizeMake(CGFloor(ABS(dimensions.width)), CGFloor(ABS(dimensions.height)));
            NSTimeInterval duration = CMTimeGetSeconds(asset.duration);

            UIImage *previewImage = nil;
            AVAssetImageGenerator *generator = [[AVAssetImageGenerator alloc] initWithAsset:asset];
            generator.appliesPreferredTrackTransform = true;
            generator.maximumSize = CGSizeMake(TGPollMediaPreviewSide * 2.0f, TGPollMediaPreviewSide * 2.0f);
            CGImageRef frame = [generator copyCGImageAtTime:kCMTimeZero actualTime:NULL error:NULL];
            if (frame != NULL)
            {
                previewImage = [[UIImage alloc] initWithCGImage:frame];
                CGImageRelease(frame);
            }

            NSMutableDictionary *result = [[NSMutableDictionary alloc] init];
            result[@"duration"] = @(duration);
            result[@"dimensions"] = [NSValue valueWithCGSize:dimensions];
            if (previewImage != nil)
                result[@"previewImage"] = previewImage;

            NSString *preset = [[AVAssetExportSession exportPresetsCompatibleWithAsset:asset] containsObject:AVAssetExportPresetMediumQuality] ? AVAssetExportPresetMediumQuality : AVAssetExportPresetPassthrough;
            AVAssetExportSession *session = [[AVAssetExportSession alloc] initWithAsset:asset presetName:preset];
            NSString *outputPath = TGTemporaryFileName(@"mp4");
            if (session == nil || ![session.supportedFileTypes containsObject:AVFileTypeMPEG4])
            {
                result[@"path"] = path;
                result[@"mimeType"] = @"video/quicktime";
                result[@"fileName"] = @"video.mov";
                [subscriber putNext:result];
                [subscriber putCompletion];
                return nil;
            }
            session.outputURL = [NSURL fileURLWithPath:outputPath];
            session.outputFileType = AVFileTypeMPEG4;
            session.shouldOptimizeForNetworkUse = true;
            [session exportAsynchronouslyWithCompletionHandler:^
            {
                if (session.status == AVAssetExportSessionStatusCompleted)
                {
                    result[@"path"] = outputPath;
                    result[@"mimeType"] = @"video/mp4";
                    result[@"fileName"] = @"video.mp4";
                    result[@"temporary"] = @true;
                    [subscriber putNext:result];
                    [subscriber putCompletion];
                }
                else
                    [subscriber putError:nil];
            }];
            return [[SBlockDisposable alloc] initWithBlock:^
            {
                [session cancelExport];
            }];
        }];
    }
#endif
    return [SSignal defer:^SSignal *
    {
        NSTimeInterval duration = 0.0;
        CGSize dimensions = CGSizeZero;
        TGPollMovieReadInfo(path, &duration, &dimensions);
        UIImage *thumbnail = OGPlatformVideoThumbnailAtURL([NSURL fileURLWithPath:path], 0.0, CGSizeZero);
        NSMutableDictionary *result = [[NSMutableDictionary alloc] initWithDictionary:@{@"path": path, @"mimeType": @"video/quicktime", @"fileName": @"video.mov", @"duration": @(duration), @"dimensions": [NSValue valueWithCGSize:dimensions]}];
        UIImage *previewImage = [self image:thumbnail fittedToSide:TGPollMediaPreviewSide * 2.0f];
        if (previewImage != nil)
            result[@"previewImage"] = previewImage;
        return [SSignal single:result];
    }];
}

+ (SSignal *)uploadedThumbnailWithImage:(UIImage *)image
{
    NSData *data = image != nil ? UIImageJPEGRepresentation(image, TGPollMediaThumbnailQuality) : nil;
    if (data.length == 0)
        return [SSignal single:[NSNull null]];
    return [[[self uploadedFileWithOptions:@{@"data": data, @"mediaTypeTag": @(TGNetworkMediaTypeTagImage)}] filter:^bool(id next)
    {
        return ![next isKindOfClass:[NSNumber class]];
    }] catch:^SSignal *(__unused id error)
    {
        return [SSignal single:[NSNull null]];
    }];
}

+ (SSignal *)uploadedDocumentWithPath:(NSString *)path mimeType:(NSString *)mimeType attributes:(NSArray *)attributes previewImage:(UIImage *)previewImage mediaTypeTag:(TGNetworkMediaTypeTag)mediaTypeTag peerId:(int64_t)peerId accessHash:(int64_t)accessHash
{
    return [[self uploadedThumbnailWithImage:previewImage] mapToSignal:^SSignal *(id thumbnail)
    {
        return [[self uploadedFileWithOptions:@{@"file": path, @"mediaTypeTag": @(mediaTypeTag)}] mapToSignal:^SSignal *(id next)
        {
            if ([next isKindOfClass:[NSNumber class]])
                return [SSignal single:next];
            TLInputMediaUploadedDocument *uploadedDocument = [[TLInputMediaUploadedDocument alloc] init];
            uploadedDocument.file = next;
            if ([thumbnail isKindOfClass:[TLInputFile class]])
            {
                uploadedDocument.flags |= (1 << 2);
                uploadedDocument.thumb = thumbnail;
            }
            uploadedDocument.mime_type = mimeType.length != 0 ? mimeType : @"application/octet-stream";
            uploadedDocument.attributes = attributes;
            return [self attachedMediaWithUploadedMedia:uploadedDocument previewImage:previewImage peerId:peerId accessHash:accessHash];
        }];
    }];
}

+ (SSignal *)uploadedVideoWithPath:(NSString *)path peerId:(int64_t)peerId accessHash:(int64_t)accessHash
{
    return [[[self preparedVideoWithPath:path] startOn:[SQueue concurrentDefaultQueue]] mapToSignal:^SSignal *(NSDictionary *video)
    {
        CGSize dimensions = [video[@"dimensions"] CGSizeValue];
        TLDocumentAttribute$documentAttributeVideo *videoAttribute = [[TLDocumentAttribute$documentAttributeVideo alloc] init];
        videoAttribute.flags = (1 << 1);
        videoAttribute.duration = (int32_t)[video[@"duration"] doubleValue];
        videoAttribute.w = (int32_t)dimensions.width;
        videoAttribute.h = (int32_t)dimensions.height;
        TLDocumentAttribute$documentAttributeFilename *fileNameAttribute = [[TLDocumentAttribute$documentAttributeFilename alloc] init];
        fileNameAttribute.file_name = video[@"fileName"];

        NSString *videoPath = video[@"path"];
        bool temporary = [video[@"temporary"] boolValue];
        return [[self uploadedDocumentWithPath:videoPath mimeType:video[@"mimeType"] attributes:@[videoAttribute, fileNameAttribute] previewImage:video[@"previewImage"] mediaTypeTag:TGNetworkMediaTypeTagVideo peerId:peerId accessHash:accessHash] onDispose:^
        {
            if (temporary)
                [[NSFileManager defaultManager] removeItemAtPath:videoPath error:NULL];
        }];
    }];
}

+ (SSignal *)uploadedDocumentWithPath:(NSString *)path fileName:(NSString *)fileName mimeType:(NSString *)mimeType peerId:(int64_t)peerId accessHash:(int64_t)accessHash
{
    TLDocumentAttribute$documentAttributeFilename *fileNameAttribute = [[TLDocumentAttribute$documentAttributeFilename alloc] init];
    fileNameAttribute.file_name = fileName.length != 0 ? fileName : [path lastPathComponent];
    return [self uploadedDocumentWithPath:path mimeType:mimeType attributes:@[fileNameAttribute] previewImage:nil mediaTypeTag:TGNetworkMediaTypeTagDocument peerId:peerId accessHash:accessHash];
}

+ (TGPollAttachedMedia *)attachedMediaWithDocument:(TGDocumentMediaAttachment *)document
{
    if (document.documentId == 0)
        return nil;
    NSData *fileReference = [document.originInfo fileReferenceForDocumentId:document.documentId accessHash:document.accessHash] ?: document.originInfo.fileReference;
    TLInputDocument$inputDocument *inputDocument = [[TLInputDocument$inputDocument alloc] init];
    inputDocument.n_id = document.documentId;
    inputDocument.access_hash = document.accessHash;
    inputDocument.file_reference = fileReference ?: [NSData data];
    TLInputMediaDocument *inputMedia = [[TLInputMediaDocument alloc] init];
    inputMedia.n_id = inputDocument;
    return [[TGPollAttachedMedia alloc] initWithAttachment:document inputMedia:inputMedia previewImage:nil];
}

+ (TGPollAttachedMedia *)attachedMediaWithAttachment:(TGMediaAttachment *)attachment
{
    if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]])
        return [self attachedMediaWithDocument:(TGDocumentMediaAttachment *)attachment];
    if ([attachment isKindOfClass:[TGImageMediaAttachment class]])
    {
        TGImageMediaAttachment *image = (TGImageMediaAttachment *)attachment;
        if (image.imageId == 0)
            return nil;
        TLInputPhoto$inputPhoto *inputPhoto = [[TLInputPhoto$inputPhoto alloc] init];
        inputPhoto.n_id = image.imageId;
        inputPhoto.access_hash = image.accessHash;
        inputPhoto.file_reference = image.originInfo.fileReference ?: [NSData data];
        TLInputMediaPhoto *inputMedia = [[TLInputMediaPhoto alloc] init];
        inputMedia.n_id = inputPhoto;
        return [[TGPollAttachedMedia alloc] initWithAttachment:image inputMedia:inputMedia previewImage:nil];
    }
    if ([attachment isKindOfClass:[TGVideoMediaAttachment class]])
    {
        TGVideoMediaAttachment *video = (TGVideoMediaAttachment *)attachment;
        if (video.videoId == 0)
            return nil;
        TLInputDocument$inputDocument *inputDocument = [[TLInputDocument$inputDocument alloc] init];
        inputDocument.n_id = video.videoId;
        inputDocument.access_hash = video.accessHash;
        inputDocument.file_reference = video.originInfo.fileReference ?: [NSData data];
        TLInputMediaDocument *inputMedia = [[TLInputMediaDocument alloc] init];
        inputMedia.n_id = inputDocument;
        return [[TGPollAttachedMedia alloc] initWithAttachment:video inputMedia:inputMedia previewImage:nil];
    }
    return nil;
}

@end
