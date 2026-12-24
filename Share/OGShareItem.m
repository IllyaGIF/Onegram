#import "OGShareItem.h"

#import <AVFoundation/AVFoundation.h>
#import <ImageIO/ImageIO.h>
#import <MobileCoreServices/MobileCoreServices.h>
#import <UIKit/UIKit.h>

#import "../OnegramExtensions/OGExtensionMedia.h"

static const CGFloat OGSharePhotoMaximumSide = 1280.0f;
static const CGFloat OGSharePhotoQuality = 0.85f;
static const CGFloat OGShareThumbnailMaximumSide = 320.0f;
static const CGFloat OGShareThumbnailQuality = 0.6f;
static NSString *const OGShareDefaultMimeType = @"application/octet-stream";

typedef enum {
    OGShareItemKindText,
    OGShareItemKindPhoto,
    OGShareItemKindVideo,
    OGShareItemKindAudio,
    OGShareItemKindFile
} OGShareItemKind;

static NSString *OGShareTemporaryDirectory(void)
{
    return [NSTemporaryDirectory() stringByAppendingPathComponent:@"onegram-share"];
}

static NSString *OGShareTemporaryPath(NSString *fileName)
{
    NSString *directory = [OGShareTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:true attributes:nil error:NULL];
    return [directory stringByAppendingPathComponent:fileName];
}

static NSString *OGShareTypeTag(NSString *typeIdentifier, CFStringRef tagClass)
{
    return typeIdentifier == nil ? nil : (__bridge_transfer NSString *)UTTypeCopyPreferredTagWithClass((__bridge CFStringRef)typeIdentifier, tagClass);
}

static NSString *OGShareMimeTypeForFileName(NSString *fileName)
{
    NSString *extension = [fileName pathExtension];
    if (extension.length == 0)
        return OGShareDefaultMimeType;
    NSString *typeIdentifier = (__bridge_transfer NSString *)UTTypeCreatePreferredIdentifierForTag(kUTTagClassFilenameExtension, (__bridge CFStringRef)extension, NULL);
    return OGShareTypeTag(typeIdentifier, kUTTagClassMIMEType) ?: OGShareDefaultMimeType;
}

static NSString *OGShareWriteImage(CGImageRef image, CGFloat quality, NSString *fileName)
{
    CGSize size = CGSizeMake(CGImageGetWidth(image), CGImageGetHeight(image));
    UIGraphicsBeginImageContextWithOptions(size, true, 1.0f);
    [[UIColor whiteColor] setFill];
    UIRectFill(CGRectMake(0.0f, 0.0f, size.width, size.height));
    [[UIImage imageWithCGImage:image] drawInRect:CGRectMake(0.0f, 0.0f, size.width, size.height)];
    UIImage *flattened = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    NSString *path = OGShareTemporaryPath(fileName);
    return [UIImageJPEGRepresentation(flattened, quality) writeToFile:path atomically:true] ? path : nil;
}

@implementation OGSharePreparedMedia

@end

@implementation OGShareItem
{
    OGShareItemKind _kind;
    NSURL *_fileURL;
    AVAssetExportSession *_exportSession;
}

- (instancetype)initWithText:(NSString *)text
{
    self = [super init];
    if (self != nil)
    {
        _kind = OGShareItemKindText;
        _text = text;
    }
    return self;
}

- (instancetype)initWithKind:(OGShareItemKind)kind fileURL:(NSURL *)fileURL
{
    self = [super init];
    if (self != nil)
    {
        _kind = kind;
        _fileURL = fileURL;
    }
    return self;
}

+ (void)removeTemporaryFiles
{
    [[NSFileManager defaultManager] removeItemAtPath:OGShareTemporaryDirectory() error:NULL];
}

+ (NSString *)typeIdentifierForProvider:(NSItemProvider *)provider kind:(OGShareItemKind *)kind
{
    static const struct
    {
        CFStringRef const *typeIdentifier;
        OGShareItemKind kind;
    } types[] = {
        {&kUTTypeGIF, OGShareItemKindFile},
        {&kUTTypeImage, OGShareItemKindPhoto},
        {&kUTTypeMovie, OGShareItemKindVideo},
        {&kUTTypeAudio, OGShareItemKindAudio},
        {&kUTTypeFileURL, OGShareItemKindFile},
        {&kUTTypeURL, OGShareItemKindText},
        {&kUTTypePlainText, OGShareItemKindText}
    };
    for (size_t index = 0; index < sizeof(types) / sizeof(types[0]); index++)
    {
        NSString *typeIdentifier = (__bridge NSString *)*types[index].typeIdentifier;
        if ([provider hasItemConformingToTypeIdentifier:typeIdentifier])
        {
            *kind = types[index].kind;
            return typeIdentifier;
        }
    }
    *kind = OGShareItemKindFile;
    return provider.registeredTypeIdentifiers.firstObject;
}

+ (instancetype)itemWithData:(NSData *)data kind:(OGShareItemKind)kind typeIdentifier:(NSString *)typeIdentifier
{
    if (kind == OGShareItemKindText)
    {
        NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        return text.length == 0 ? nil : [[self alloc] initWithText:text];
    }
    NSString *extension = OGShareTypeTag(typeIdentifier, kUTTagClassFilenameExtension);
    NSString *path = OGShareTemporaryPath(extension == nil ? @"file" : [@"file" stringByAppendingPathExtension:extension]);
    return [data writeToFile:path atomically:true] ? [[self alloc] initWithKind:kind fileURL:[NSURL fileURLWithPath:path]] : nil;
}

+ (instancetype)itemWithValue:(id)value kind:(OGShareItemKind)kind typeIdentifier:(NSString *)typeIdentifier
{
    if ([value isKindOfClass:[NSURL class]])
    {
        NSURL *url = value;
        if (![url isFileURL])
            return [[self alloc] initWithText:[url absoluteString]];
        return [[self alloc] initWithKind:kind == OGShareItemKindText ? OGShareItemKindFile : kind fileURL:url];
    }
    if ([value isKindOfClass:[NSAttributedString class]])
        value = [(NSAttributedString *)value string];
    if ([value isKindOfClass:[NSString class]])
        return [(NSString *)value length] == 0 ? nil : [[self alloc] initWithText:value];
    if ([value isKindOfClass:[UIImage class]])
    {
        NSData *data = UIImageJPEGRepresentation(value, 1.0f);
        return data == nil ? nil : [self itemWithData:data kind:OGShareItemKindPhoto typeIdentifier:(__bridge NSString *)kUTTypeJPEG];
    }
    if ([value isKindOfClass:[NSData class]])
        return [self itemWithData:value kind:kind typeIdentifier:typeIdentifier];
    return nil;
}

+ (void)loadItemsFromExtensionItems:(NSArray *)extensionItems completion:(void (^)(NSArray *items))completion
{
    NSMutableArray *providers = [[NSMutableArray alloc] init];
    NSMutableArray *contentTexts = [[NSMutableArray alloc] init];
    for (NSExtensionItem *extensionItem in extensionItems)
    {
        [providers addObjectsFromArray:extensionItem.attachments];
        if (extensionItem.attributedContentText.length != 0)
            [contentTexts addObject:extensionItem.attributedContentText.string];
    }

    NSMutableDictionary *loadedItems = [[NSMutableDictionary alloc] init];
    dispatch_queue_t queue = dispatch_queue_create("dev.IllyaGIF.Onegram.ShareItems", DISPATCH_QUEUE_SERIAL);
    dispatch_group_t group = dispatch_group_create();
    [providers enumerateObjectsUsingBlock:^(NSItemProvider *provider, NSUInteger index, __unused BOOL *stop)
    {
        OGShareItemKind kind = OGShareItemKindFile;
        NSString *typeIdentifier = [self typeIdentifierForProvider:provider kind:&kind];
        if (typeIdentifier == nil)
            return;
        dispatch_group_enter(group);
        [provider loadItemForTypeIdentifier:typeIdentifier options:nil completionHandler:^(id value, __unused NSError *error)
        {
            OGShareItem *item = [self itemWithValue:value kind:kind typeIdentifier:typeIdentifier];
            dispatch_async(queue, ^
            {
                if (item != nil)
                    loadedItems[@(index)] = item;
                dispatch_group_leave(group);
            });
        }];
    }];
    dispatch_group_notify(group, dispatch_get_main_queue(), ^
    {
        NSMutableArray *items = [[NSMutableArray alloc] init];
        NSMutableSet *texts = [[NSMutableSet alloc] init];
        for (NSNumber *index in [[loadedItems allKeys] sortedArrayUsingSelector:@selector(compare:)])
        {
            OGShareItem *item = loadedItems[index];
            if (item.text != nil && [texts containsObject:item.text])
                continue;
            if (item.text != nil)
                [texts addObject:item.text];
            [items addObject:item];
        }
        if (items.count == 0)
        {
            for (NSString *text in contentTexts)
                [items addObject:[[OGShareItem alloc] initWithText:text]];
        }
        completion(items);
    });
}

- (void)prepareMediaWithCompletion:(void (^)(OGSharePreparedMedia *media))completion
{
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
    {
        switch (self->_kind)
        {
            case OGShareItemKindText:
                [self finishWithMedia:nil completion:completion];
                break;
            case OGShareItemKindPhoto:
                [self finishWithMedia:[self preparedPhoto] ?: [self preparedFileWithAttributes:@[]] completion:completion];
                break;
            case OGShareItemKindVideo:
                [self exportVideoWithCompletion:completion];
                break;
            case OGShareItemKindAudio:
                [self finishWithMedia:[self preparedFileWithAttributes:@[[self audioAttribute]]] completion:completion];
                break;
            case OGShareItemKindFile:
                [self finishWithMedia:[self preparedFileWithAttributes:@[]] completion:completion];
                break;
        }
    });
}

- (void)finishWithMedia:(OGSharePreparedMedia *)media completion:(void (^)(OGSharePreparedMedia *media))completion
{
    dispatch_async(dispatch_get_main_queue(), ^
    {
        completion(media);
    });
}

- (OGSharePreparedMedia *)preparedPhoto
{
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)_fileURL, NULL);
    if (source == NULL)
        return nil;
    NSDictionary *options = @{(__bridge id)kCGImageSourceCreateThumbnailFromImageAlways: @true, (__bridge id)kCGImageSourceCreateThumbnailWithTransform: @true, (__bridge id)kCGImageSourceThumbnailMaxPixelSize: @(OGSharePhotoMaximumSide)};
    CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    if (image == NULL)
        return nil;
    OGSharePreparedMedia *media = [[OGSharePreparedMedia alloc] init];
    media.isPhoto = true;
    media.fileName = @"photo.jpg";
    media.path = OGShareWriteImage(image, OGSharePhotoQuality, media.fileName);
    CGImageRelease(image);
    return media.path == nil ? nil : media;
}

- (OGSharePreparedMedia *)preparedFileWithAttributes:(NSArray *)attributes
{
    NSNumber *isDirectory = nil;
    [_fileURL getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:NULL];
    if ([isDirectory boolValue])
        return nil;
    OGSharePreparedMedia *media = [[OGSharePreparedMedia alloc] init];
    media.path = _fileURL.path;
    media.fileName = _fileURL.lastPathComponent;
    media.mimeType = OGShareMimeTypeForFileName(media.fileName);
    media.attributes = [attributes arrayByAddingObject:OGExtensionFilenameAttribute(media.fileName)];
    return media;
}

- (NSData *)audioAttribute
{
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:_fileURL options:nil];
    NSString *(^value)(NSString *) = ^NSString *(NSString *key)
    {
        AVMetadataItem *item = [AVMetadataItem metadataItemsFromArray:asset.commonMetadata withKey:key keySpace:AVMetadataKeySpaceCommon].firstObject;
        return item.stringValue;
    };
    Float64 duration = CMTimeGetSeconds(asset.duration);
    return OGExtensionAudioAttribute(isfinite(duration) ? (int32_t)duration : 0, value(AVMetadataCommonKeyTitle), value(AVMetadataCommonKeyArtist));
}

- (void)exportVideoWithCompletion:(void (^)(OGSharePreparedMedia *media))completion
{
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:_fileURL options:nil];
    NSArray *presets = [AVAssetExportSession exportPresetsCompatibleWithAsset:asset];
    NSString *preset = [presets containsObject:AVAssetExportPreset1280x720] ? AVAssetExportPreset1280x720 : AVAssetExportPresetMediumQuality;
    AVAssetExportSession *session = [[AVAssetExportSession alloc] initWithAsset:asset presetName:preset];
    if (session == nil || ![session.supportedFileTypes containsObject:AVFileTypeMPEG4])
    {
        [self finishWithMedia:[self preparedFileWithAttributes:@[]] completion:completion];
        return;
    }
    NSString *path = OGShareTemporaryPath(@"video.mp4");
    session.outputURL = [NSURL fileURLWithPath:path];
    session.outputFileType = AVFileTypeMPEG4;
    session.shouldOptimizeForNetworkUse = true;
    _exportSession = session;
    [session exportAsynchronouslyWithCompletionHandler:^
    {
        bool exported = self->_exportSession.status == AVAssetExportSessionStatusCompleted;
        self->_exportSession = nil;
        [self finishWithMedia:exported ? [self preparedVideoAtPath:path] : [self preparedFileWithAttributes:@[]] completion:completion];
    }];
}

- (OGSharePreparedMedia *)preparedVideoAtPath:(NSString *)path
{
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:path] options:nil];
    AVAssetTrack *track = [asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
    CGSize size = CGRectApplyAffineTransform(CGRectMake(0.0f, 0.0f, track.naturalSize.width, track.naturalSize.height), track.preferredTransform).size;

    OGSharePreparedMedia *media = [[OGSharePreparedMedia alloc] init];
    media.path = path;
    media.fileName = path.lastPathComponent;
    media.mimeType = @"video/mp4";
    media.attributes = @[OGExtensionVideoAttribute(size, (int32_t)ceil(CMTimeGetSeconds(asset.duration))), OGExtensionFilenameAttribute(media.fileName)];

    AVAssetImageGenerator *generator = [AVAssetImageGenerator assetImageGeneratorWithAsset:asset];
    generator.appliesPreferredTrackTransform = true;
    generator.maximumSize = CGSizeMake(OGShareThumbnailMaximumSide, OGShareThumbnailMaximumSide);
    CGImageRef image = [generator copyCGImageAtTime:kCMTimeZero actualTime:NULL error:NULL];
    if (image != NULL)
    {
        media.thumbnailPath = OGShareWriteImage(image, OGShareThumbnailQuality, @"thumb.jpg");
        CGImageRelease(image);
    }
    return media;
}

@end
