#import "OGPluginMediaCapture.h"

#if OG_PLUGINS_AVAILABLE

#import "OGPlugins.h"

#import "OGPluginSceneView.h"
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <ImageIO/ImageIO.h>
#import <MobileCoreServices/MobileCoreServices.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>
#import <zlib.h>
#import <math.h>

static NSData *OGCapturePNG(CGImageRef image)
{
    NSMutableData *data = [[NSMutableData alloc] init];
    CGImageDestinationRef destination = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, kUTTypePNG, 1, NULL);
    if (destination == NULL)
        return nil;
    CGImageDestinationAddImage(destination, image, NULL);
    BOOL success = CGImageDestinationFinalize(destination);
    CFRelease(destination);
    return success ? data : nil;
}

static uint32_t OGCaptureBig32(const uint8_t *bytes)
{
    return ((uint32_t)bytes[0] << 24) | ((uint32_t)bytes[1] << 16) | ((uint32_t)bytes[2] << 8) | bytes[3];
}

static void OGCaptureAppend32(NSMutableData *data, uint32_t value)
{
    uint8_t bytes[4] = {(uint8_t)(value >> 24), (uint8_t)(value >> 16), (uint8_t)(value >> 8), (uint8_t)value};
    [data appendBytes:bytes length:4];
}

static NSData *OGCaptureChunk(const char type[4], NSData *payload)
{
    NSMutableData *result = [[NSMutableData alloc] initWithCapacity:payload.length + 12];
    OGCaptureAppend32(result, (uint32_t)payload.length);
    [result appendBytes:type length:4];
    [result appendData:payload];
    uLong checksum = crc32(0, (const Bytef *)type, 4);
    checksum = crc32(checksum, payload.bytes, (uInt)payload.length);
    OGCaptureAppend32(result, (uint32_t)checksum);
    return result;
}

@interface OGCaptureSession : NSObject

@property (nonatomic, strong) OGPluginSceneView *scene;
@property (nonatomic, strong) UIView *surface;
@property (nonatomic, strong) NSOperationQueue *encoder;
@property (nonatomic, strong) NSString *destination;
@property (nonatomic, strong) NSString *temporary;
@property (nonatomic, strong) NSString *format;
@property (nonatomic, copy) void (^completion)(NSString *, NSString *);
@property (nonatomic) CGSize size;
@property (nonatomic) NSUInteger fps;
@property (nonatomic) NSUInteger count;
@property (nonatomic) NSUInteger index;
@property (nonatomic) CFTimeInterval started;
@property (nonatomic) CFTimeInterval waitingSince;
@property (nonatomic) NSUInteger waitingIndex;
@property (atomic) BOOL cancelled;
@property (atomic) BOOL finished;
@property (nonatomic, strong) NSMutableData *apng;
@property (nonatomic) uint32_t sequence;
@property (nonatomic) CGImageDestinationRef gif;
@property (nonatomic, strong) AVAssetWriter *writer;
@property (nonatomic, strong) AVAssetWriterInput *writerInput;
@property (nonatomic, strong) AVAssetWriterInputPixelBufferAdaptor *adaptor;

- (void)begin;
- (void)step;
- (void)encodeImage:(CGImageRef)image index:(NSUInteger)index;
- (void)finishWithError:(NSString *)error;
- (void)cancel;

@end

@implementation OGCaptureSession

- (void)begin
{
    if (_cancelled)
        return;
    if (_scene != nil)
    {
        _scene.frame = CGRectMake(0, 0, _size.width, _size.height);
        [_scene layoutIfNeeded];
        [_scene prepareCaptureAtTime:0];
    }
    _started = CACurrentMediaTime();
    _waitingSince = _started;
    _encoder = [[NSOperationQueue alloc] init];
    _encoder.maxConcurrentOperationCount = 1;
    _temporary = [_destination stringByAppendingString:@".partial"];
    [[NSFileManager defaultManager] removeItemAtPath:_temporary error:NULL];
    [self performSelector:@selector(step) withObject:nil afterDelay:.4];
}

- (void)step
{
    if (_cancelled)
        return;
    if (_index >= _count)
    {
        [_encoder addOperationWithBlock:^{ [self finishWithError:nil]; }];
        return;
    }
    if (_surface != nil)
    {
        CFTimeInterval remaining = (CFTimeInterval)_index / _fps - (CACurrentMediaTime() - _started);
        if (remaining > 0)
        {
            [self performSelector:@selector(step) withObject:nil afterDelay:MIN(remaining, .1)];
            return;
        }
    }
    if (_waitingIndex != _index)
    {
        _waitingIndex = _index;
        _waitingSince = CACurrentMediaTime();
    }
    if (_scene != nil)
        [_scene prepareCaptureAtTime:(CFTimeInterval)_index / _fps];
    if (_scene != nil && ![_scene captureReady])
    {
        if (CACurrentMediaTime() - _waitingSince > 3)
            [self finishWithError:@"Scene media could not be prepared for capture"];
        else
            [self performSelector:@selector(step) withObject:nil afterDelay:.05];
        return;
    }
    UIGraphicsBeginImageContextWithOptions(_size, NO, 1);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (context != NULL)
    {
        CALayer *source = _scene != nil ? _scene.layer : _surface.layer;
        if (_surface != nil && source.bounds.size.width > 0 && source.bounds.size.height > 0)
            CGContextScaleCTM(context, _size.width / source.bounds.size.width, _size.height / source.bounds.size.height);
        CALayer *layer = source.presentationLayer;
        [(layer != nil ? layer : source) renderInContext:context];
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    CGImageRef pixels = image.CGImage == NULL ? NULL : CGImageCreateCopy(image.CGImage);
    UIGraphicsEndImageContext();
    if (pixels == NULL)
    {
        [self finishWithError:@"Scene capture returned no pixels"];
        return;
    }
    NSUInteger frameIndex = _index++;
    [_encoder addOperationWithBlock:^{
        [self encodeImage:pixels index:frameIndex];
        CGImageRelease(pixels);
        dispatch_async(dispatch_get_main_queue(), ^{ [self step]; });
    }];
}

- (BOOL)appendAPNG:(CGImageRef)image index:(NSUInteger)index
{
    NSData *png = OGCapturePNG(image);
    if (png.length < 33)
        return NO;
    const uint8_t *bytes = png.bytes;
    if (memcmp(bytes, "\x89PNG\r\n\x1a\n", 8) != 0 || OGCaptureBig32(bytes + 8) != 13 || memcmp(bytes + 12, "IHDR", 4) != 0)
        return NO;
    if (index == 0)
    {
        _apng = [[NSMutableData alloc] initWithCapacity:4096];
        [_apng appendBytes:bytes length:8];
        [_apng appendBytes:bytes + 8 length:25];
        NSMutableData *control = [[NSMutableData alloc] init];
        OGCaptureAppend32(control, (uint32_t)_count);
        OGCaptureAppend32(control, 0);
        [_apng appendData:OGCaptureChunk("acTL", control)];
    }
    NSMutableData *frame = [[NSMutableData alloc] init];
    OGCaptureAppend32(frame, _sequence++);
    OGCaptureAppend32(frame, (uint32_t)_size.width);
    OGCaptureAppend32(frame, (uint32_t)_size.height);
    OGCaptureAppend32(frame, 0);
    OGCaptureAppend32(frame, 0);
    uint8_t delay[6] = {0, 1, (uint8_t)(_fps >> 8), (uint8_t)_fps, 0, 0};
    [frame appendBytes:delay length:sizeof(delay)];
    [_apng appendData:OGCaptureChunk("fcTL", frame)];
    NSUInteger offset = 33;
    BOOL found = NO;
    while (offset + 12 <= png.length)
    {
        uint32_t length = OGCaptureBig32(bytes + offset);
        if (length > png.length - offset - 12)
            return NO;
        const uint8_t *type = bytes + offset + 4;
        if (memcmp(type, "IDAT", 4) == 0)
        {
            NSData *payload = [NSData dataWithBytes:bytes + offset + 8 length:length];
            if (index == 0)
                [_apng appendData:OGCaptureChunk("IDAT", payload)];
            else
            {
                NSMutableData *frameData = [[NSMutableData alloc] init];
                OGCaptureAppend32(frameData, _sequence++);
                [frameData appendData:payload];
                [_apng appendData:OGCaptureChunk("fdAT", frameData)];
            }
            found = YES;
        }
        offset += length + 12;
    }
    return found && _apng.length <= 32 * 1024 * 1024;
}

- (BOOL)appendVideo:(CGImageRef)image index:(NSUInteger)index
{
    if (_writer == nil)
    {
        NSError *error = nil;
        _writer = [[AVAssetWriter alloc] initWithURL:[NSURL fileURLWithPath:_temporary]
                                                fileType:AVFileTypeQuickTimeMovie error:&error];
        if (_writer == nil)
            return NO;
        NSDictionary *settings = @{ AVVideoCodecKey: AVVideoCodecH264,
                                     AVVideoWidthKey: @((NSInteger)_size.width),
                                     AVVideoHeightKey: @((NSInteger)_size.height) };
        _writerInput = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:settings];
        _writerInput.expectsMediaDataInRealTime = NO;
        NSDictionary *attributes = @{ (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32ARGB),
                                      (id)kCVPixelBufferWidthKey: @((NSInteger)_size.width),
                                      (id)kCVPixelBufferHeightKey: @((NSInteger)_size.height),
                                      (id)kCVPixelBufferCGImageCompatibilityKey: @YES,
                                      (id)kCVPixelBufferCGBitmapContextCompatibilityKey: @YES };
        _adaptor = [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:_writerInput
                                                                           sourcePixelBufferAttributes:attributes];
        [_writer addInput:_writerInput];
        if (![_writer startWriting])
            return NO;
        [_writer startSessionAtSourceTime:kCMTimeZero];
    }
    CVPixelBufferRef buffer = NULL;
    if (_adaptor.pixelBufferPool == NULL || CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, _adaptor.pixelBufferPool, &buffer) != kCVReturnSuccess)
        return NO;
    CVPixelBufferLockBaseAddress(buffer, 0);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(CVPixelBufferGetBaseAddress(buffer), (size_t)_size.width,
                                                  (size_t)_size.height, 8, CVPixelBufferGetBytesPerRow(buffer),
                                                  space, kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (context == NULL)
    {
        CVPixelBufferUnlockBaseAddress(buffer, 0);
        CVPixelBufferRelease(buffer);
        return NO;
    }
    CGContextTranslateCTM(context, 0, _size.height);
    CGContextScaleCTM(context, 1, -1);
    CGContextDrawImage(context, CGRectMake(0, 0, _size.width, _size.height), image);
    CGContextRelease(context);
    CVPixelBufferUnlockBaseAddress(buffer, 0);
    CFTimeInterval started = CACurrentMediaTime();
    while (!_writerInput.readyForMoreMediaData && CACurrentMediaTime() - started < 5 && !_cancelled)
        [NSThread sleepForTimeInterval:.01];
    BOOL appended = !_cancelled && _writerInput.readyForMoreMediaData &&
                    [_adaptor appendPixelBuffer:buffer withPresentationTime:CMTimeMake((int64_t)index, (int32_t)_fps)];
    CVPixelBufferRelease(buffer);
    return appended;
}

- (void)encodeImage:(CGImageRef)image index:(NSUInteger)index
{
    if (_cancelled)
        return;
    BOOL success = NO;
    if ([_format isEqualToString:@"png"])
    {
        NSData *data = OGCapturePNG(image);
        success = data != nil && [data writeToFile:_temporary atomically:YES];
    }
    else if ([_format isEqualToString:@"gif"])
    {
        if (_gif == NULL)
            _gif = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:_temporary], kUTTypeGIF, _count, NULL);
        if (_gif != NULL)
        {
            NSDictionary *options = @{ (id)kCGImagePropertyGIFDictionary:
                                           @{ (id)kCGImagePropertyGIFDelayTime: @(1.0 / _fps) } };
            CGImageDestinationAddImage(_gif, image, (__bridge CFDictionaryRef)options);
            success = YES;
        }
    }
    else if ([_format isEqualToString:@"apng"])
        success = [self appendAPNG:image index:index];
    else
        success = [self appendVideo:image index:index];
    if (!success)
    {
        _cancelled = YES;
        [self finishWithError:@"Media encoder failed"];
    }
}

- (void)finishWithError:(NSString *)error
{
    @synchronized (self)
    {
        if (_finished)
            return;
        _finished = YES;
    }
    if (error == nil && _cancelled)
        error = @"Scene capture cancelled";
    if (error == nil && _gif != NULL && !CGImageDestinationFinalize(_gif))
        error = @"GIF encoding failed";
    if (_gif != NULL)
    {
        CFRelease(_gif);
        _gif = NULL;
    }
    if (_writer != nil)
    {
        if (error == nil)
        {
            [_writerInput markAsFinished];
            if (![_writer finishWriting] || _writer.status != AVAssetWriterStatusCompleted)
                error = @"Video encoding failed";
        }
        else
            [_writer cancelWriting];
    }
    if (error == nil && [_format isEqualToString:@"apng"])
    {
        [_apng appendData:OGCaptureChunk("IEND", [NSData data])];
        if (![_apng writeToFile:_temporary atomically:YES])
            error = @"APNG encoding failed";
        _apng = nil;
    }
    if (error == nil && ![[NSFileManager defaultManager] moveItemAtPath:_temporary toPath:_destination error:NULL])
        error = @"Could not save captured media";
    if (error != nil)
        [[NSFileManager defaultManager] removeItemAtPath:_temporary error:NULL];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (_scene != nil)
        {
            [_scene stop];
            _scene = nil;
        }
        _surface = nil;
        void (^callback)(NSString *, NSString *) = _completion;
        _completion = nil;
        if (callback != nil)
            callback(error == nil ? _destination : nil, error);
    });
}

- (void)cancel
{
    if (_finished)
        return;
    _cancelled = YES;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(step) object:nil];
    [_encoder addOperationWithBlock:^{ [self finishWithError:@"Scene capture cancelled"]; }];
}

- (void)dealloc
{
    if (_gif != NULL)
        CFRelease(_gif);
}

@end

static OGCaptureSession *OGCaptureStart(OGPluginSceneView *scene, UIView *surface, NSDictionary *options, void (^completion)(NSString *, NSString *))
{
    if (![NSThread isMainThread] || ![options isKindOfClass:[NSDictionary class]] || completion == nil || (scene == nil && surface == nil))
        return nil;
    CGSize size = CGSizeMake([options[@"width"] doubleValue], [options[@"height"] doubleValue]);
    NSString *format = options[@"format"];
    NSString *destination = options[@"path"];
    NSUInteger fps = [options[@"fps"] unsignedIntegerValue];
    NSUInteger count = [options[@"frames"] unsignedIntegerValue];
    BOOL supported = [@[@"png", @"gif", @"apng", @"mov"] containsObject:format];
    if (!supported || ![destination isKindOfClass:[NSString class]] || ![destination isAbsolutePath] ||
        size.width < 1 || size.height < 1 || size.width > 1024 || size.height > 1024 ||
        fps < 1 || fps > 24 || count < 1 || count > 1440 ||
        (size.width * size.height * count > 1024.0 * 1024.0 * 600))
        return nil;
    NSString *resolved = OGPythonAuditWritablePath(destination);
    if (resolved == nil || [[NSFileManager defaultManager] fileExistsAtPath:resolved])
        return nil;
    OGCaptureSession *session = [[OGCaptureSession alloc] init];
    session.scene = scene;
    session.surface = surface;
    session.size = size;
    session.format = format;
    session.destination = resolved;
    session.fps = fps;
    session.count = count;
    session.completion = completion;
    [session begin];
    return session;
}

@interface OGPhotoLibrarySave : NSObject

@property (nonatomic, copy) void (^completion)(NSString *);

- (void)finish:(NSError *)error;

@end

static NSMutableSet *OGCapturePhotoSaves(void)
{
    static NSMutableSet *saves;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ saves = [[NSMutableSet alloc] init]; });
    return saves;
}

@implementation OGPhotoLibrarySave

- (void)finish:(NSError *)error
{
    if (_completion != nil)
        _completion(error == nil ? nil : error.localizedDescription);
    _completion = nil;
    [OGCapturePhotoSaves() removeObject:self];
}

- (void)image:(UIImage *)image didFinishSavingWithError:(NSError *)error contextInfo:(void *)context
{
    [self finish:error];
}

- (void)video:(NSString *)path didFinishSavingWithError:(NSError *)error contextInfo:(void *)context
{
    [self finish:error];
}

@end

@implementation OGPluginMediaCapture

+ (id)captureDescription:(NSDictionary *)description options:(NSDictionary *)options completion:(void (^)(NSString *, NSString *))completion
{
    if (![description isKindOfClass:[NSDictionary class]] || ![NSThread isMainThread])
        return nil;
    OGPluginSceneView *scene = [OGPluginSceneView viewWithDescription:description];
    if (scene == nil)
        return nil;
    return OGCaptureStart(scene, nil, options, completion);
}

+ (id)captureView:(UIView *)view options:(NSDictionary *)options completion:(void (^)(NSString *, NSString *))completion
{
    if (![view isKindOfClass:[UIView class]] || view.window == nil || view.hidden)
        return nil;
    return OGCaptureStart(nil, view, options, completion);
}

+ (BOOL)saveToPhotos:(NSString *)path completion:(void (^)(NSString *))completion
{
    if (![NSThread isMainThread] || ![path isKindOfClass:[NSString class]] || completion == nil)
        return NO;
    NSString *resolved = OGPythonAuditReadablePath(path);
    if (resolved == nil || ![[NSFileManager defaultManager] fileExistsAtPath:resolved])
        return NO;
    NSString *extension = [[path pathExtension] lowercaseString];
    if (![extension isEqualToString:@"png"] && ![extension isEqualToString:@"mov"])
        return NO;
    UIImage *image = nil;
    if ([extension isEqualToString:@"png"])
    {
        image = [UIImage imageWithContentsOfFile:resolved];
        if (image == nil)
            return NO;
    }
    else if (!UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(resolved))
        return NO;
    OGPhotoLibrarySave *save = [[OGPhotoLibrarySave alloc] init];
    save.completion = completion;
    [OGCapturePhotoSaves() addObject:save];
    if (image != nil)
        UIImageWriteToSavedPhotosAlbum(image, save, @selector(image:didFinishSavingWithError:contextInfo:), NULL);
    else
        UISaveVideoAtPathToSavedPhotosAlbum(resolved, save, @selector(video:didFinishSavingWithError:contextInfo:), NULL);
    return YES;
}

@end

#endif
