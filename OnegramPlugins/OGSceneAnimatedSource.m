#import "OGSceneAnimatedSource.h"

#if OG_PLUGINS_AVAILABLE

#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>
#import <math.h>
#import <zlib.h>
#import "../Telegraph/TGAnimatedStickerFrames.h"
#import "../thirdparty/WebP.framework/Headers/decode.h"
#import "../thirdparty/WebP.framework/Headers/demux.h"

static uint32_t OGSceneRead32(const uint8_t *bytes)
{
    return ((uint32_t)bytes[0] << 24) | ((uint32_t)bytes[1] << 16) | ((uint32_t)bytes[2] << 8) | bytes[3];
}

static uint16_t OGSceneRead16(const uint8_t *bytes)
{
    return ((uint16_t)bytes[0] << 8) | bytes[1];
}

static void OGSceneWrite32(uint8_t *bytes, uint32_t value)
{
    bytes[0] = value >> 24;
    bytes[1] = value >> 16;
    bytes[2] = value >> 8;
    bytes[3] = value;
}

static void OGSceneAppendChunk(NSMutableData *output, const char *name, const void *bytes, size_t length)
{
    uint8_t header[8];
    OGSceneWrite32(header, (uint32_t)length);
    memcpy(header + 4, name, 4);
    [output appendBytes:header length:8];
    if (length != 0)
        [output appendBytes:bytes length:length];
    uLong checksum = crc32(0L, Z_NULL, 0);
    checksum = crc32(checksum, (const Bytef *)name, 4);
    if (length != 0)
        checksum = crc32(checksum, (const Bytef *)bytes, (uInt)length);
    uint8_t crc[4];
    OGSceneWrite32(crc, (uint32_t)checksum);
    [output appendBytes:crc length:4];
}

@interface OGSceneAnimatedSource ()
{
    NSData *_sourceData;
    NSArray *_frames;
    NSData *_commonChunks;
    NSData *_imageHeader;
    CGImageSourceRef _gifSource;
    CGContextRef _context;
    NSMutableData *_canvas;
    NSMutableData *_output;
    NSUInteger _width;
    NSUInteger _height;
    NSUInteger _sourceWidth;
    NSUInteger _sourceHeight;
    NSInteger _renderedIndex;
    NSTimeInterval _duration;
    uint32_t _background;
    BOOL _isWebP;
    BOOL _isAPNG;
}

- (BOOL)prepareWebP;
- (BOOL)prepareAPNG;
- (BOOL)prepareGIF;
- (CGImageRef)copyFrameImage:(NSDictionary *)frame;

@end

@implementation OGSceneAnimatedSource

+ (BOOL)supportsFormat:(NSString *)format
{
    return [@[@"gif", @"webp", @"apng"] containsObject:format];
}

- (instancetype)initWithData:(NSData *)data width:(size_t)width height:(size_t)height format:(NSString *)format
{
    self = [super init];
    if (self == nil)
        return nil;
    if (data.length == 0 || data.length > 12 * 1024 * 1024 || width == 0 || height == 0 || width > 512 || height > 512)
        return nil;
    _sourceData = data;
    _width = width;
    _height = height;
    _renderedIndex = -1;
    _isWebP = [format isEqualToString:@"webp"];
    _isAPNG = [format isEqualToString:@"apng"];
    BOOL parsed = _isWebP ? [self prepareWebP] : (_isAPNG ? [self prepareAPNG] : [self prepareGIF]);
    if (!parsed || _frames.count == 0 || _frames.count > 600 || _duration <= 0 || _duration > 60)
        return nil;
    _canvas = [[NSMutableData alloc] initWithLength:_width * _height * 4];
    _output = [[NSMutableData alloc] initWithLength:_width * _height * 4];
    CGColorSpaceRef colors = CGColorSpaceCreateDeviceRGB();
    _context = CGBitmapContextCreate(_canvas.mutableBytes, _width, _height, 8, _width * 4, colors,
                                    kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(colors);
    if (_context == NULL)
        return nil;
    if (_isWebP && (_background >> 24) != 0)
    {
        CGContextSetRGBFillColor(_context, ((_background >> 16) & 255) / 255.0,
                                 ((_background >> 8) & 255) / 255.0, (_background & 255) / 255.0,
                                 ((_background >> 24) & 255) / 255.0);
        CGContextFillRect(_context, CGRectMake(0, 0, _width, _height));
    }
    return self;
}

- (void)dealloc
{
    if (_context != NULL)
        CGContextRelease(_context);
    if (_gifSource != NULL)
        CFRelease(_gifSource);
}

- (BOOL)prepareWebP
{
    WebPData input = { _sourceData.bytes, _sourceData.length };
    WebPDemuxer *demux = WebPDemux(&input);
    if (demux == NULL)
        return NO;
    _sourceWidth = WebPDemuxGetI(demux, WEBP_FF_CANVAS_WIDTH);
    _sourceHeight = WebPDemuxGetI(demux, WEBP_FF_CANVAS_HEIGHT);
    _background = WebPDemuxGetI(demux, WEBP_FF_BACKGROUND_COLOR);
    NSUInteger count = WebPDemuxGetI(demux, WEBP_FF_FRAME_COUNT);
    BOOL valid = _sourceWidth > 0 && _sourceHeight > 0 && _sourceWidth <= 8192 && _sourceHeight <= 8192 && count > 0 && count <= 600;
    NSMutableArray *frames = [[NSMutableArray alloc] initWithCapacity:count];
    for (NSUInteger index = 1; valid && index <= count; index++)
    {
        WebPIterator iterator;
        if (!WebPDemuxGetFrame(demux, (int)index, &iterator))
        {
            valid = NO;
            break;
        }
        valid = iterator.complete && iterator.fragment.size > 0 && iterator.width > 0 && iterator.height > 0 &&
                iterator.x_offset >= 0 && iterator.y_offset >= 0 &&
                (NSUInteger)iterator.width <= _sourceWidth && (NSUInteger)iterator.height <= _sourceHeight &&
                (NSUInteger)iterator.x_offset <= _sourceWidth - iterator.width &&
                (NSUInteger)iterator.y_offset <= _sourceHeight - iterator.height;
        if (valid)
        {
            NSTimeInterval delay = MAX(.02, iterator.duration / 1000.0);
            _duration += delay;
            [frames addObject:@{ @"bytes": [NSData dataWithBytes:iterator.fragment.bytes length:iterator.fragment.size],
                                 @"x": @(iterator.x_offset), @"y": @(iterator.y_offset),
                                 @"width": @(iterator.width), @"height": @(iterator.height),
                                 @"delay": @(delay), @"blend": @(iterator.blend_method == WEBP_MUX_BLEND),
                                 @"dispose": @(iterator.dispose_method == WEBP_MUX_DISPOSE_BACKGROUND ? 1 : 0) }];
        }
        WebPDemuxReleaseIterator(&iterator);
    }
    WebPDemuxDelete(demux);
    _frames = frames;
    return valid;
}

- (BOOL)prepareAPNG
{
    const uint8_t *input = _sourceData.bytes;
    const uint8_t signature[] = { 137, 80, 78, 71, 13, 10, 26, 10 };
    if (_sourceData.length < 45 || memcmp(input, signature, 8) != 0)
        return NO;
    NSMutableData *common = [[NSMutableData alloc] init];
    NSMutableArray *frames = [[NSMutableArray alloc] init];
    NSMutableDictionary *current = nil;
    NSMutableData *payload = nil;
    uint32_t sequence = 0;
    uint32_t declared = 0;
    BOOL seenAnimation = NO;
    BOOL seenImage = NO;
    BOOL finished = NO;
    NSUInteger cursor = 8;
    while (cursor + 12 <= _sourceData.length)
    {
        uint32_t length = OGSceneRead32(input + cursor);
        if (length > _sourceData.length - cursor - 12)
            return NO;
        const uint8_t *type = input + cursor + 4;
        const uint8_t *chunk = input + cursor + 8;
        if ((uint32_t)crc32(crc32(0L, type, 4), chunk, length) != OGSceneRead32(chunk + length))
            return NO;
        if (memcmp(type, "IHDR", 4) == 0)
        {
            if (cursor != 8 || length != 13)
                return NO;
            _sourceWidth = OGSceneRead32(chunk);
            _sourceHeight = OGSceneRead32(chunk + 4);
            if (_sourceWidth == 0 || _sourceHeight == 0 || _sourceWidth > 8192 || _sourceHeight > 8192)
                return NO;
            _imageHeader = [NSData dataWithBytes:chunk length:13];
        }
        else if (memcmp(type, "acTL", 4) == 0)
        {
            if (length != 8 || seenImage || seenAnimation)
                return NO;
            declared = OGSceneRead32(chunk);
            if (declared == 0 || declared > 600)
                return NO;
            seenAnimation = YES;
        }
        else if (memcmp(type, "fcTL", 4) == 0)
        {
            if (!seenAnimation || length != 26 || OGSceneRead32(chunk) != sequence++)
                return NO;
            if (current != nil)
            {
                if (payload.length == 0)
                    return NO;
                current[@"bytes"] = [payload copy];
                [frames addObject:current];
            }
            NSUInteger w = OGSceneRead32(chunk + 4), h = OGSceneRead32(chunk + 8);
            NSUInteger x = OGSceneRead32(chunk + 12), y = OGSceneRead32(chunk + 16);
            if (w == 0 || h == 0 || w > _sourceWidth || h > _sourceHeight ||
                x > _sourceWidth - w || y > _sourceHeight - h || chunk[24] > 2 || chunk[25] > 1)
                return NO;
            uint16_t denominator = OGSceneRead16(chunk + 22);
            NSTimeInterval delay = MAX(.02, OGSceneRead16(chunk + 20) / (double)(denominator ?: 100));
            _duration += delay;
            current = [@{ @"x": @(x), @"y": @(y), @"width": @(w), @"height": @(h),
                          @"delay": @(delay), @"dispose": @(chunk[24]), @"blend": @(chunk[25] == 1) } mutableCopy];
            payload = [[NSMutableData alloc] init];
        }
        else if (memcmp(type, "IDAT", 4) == 0)
        {
            seenImage = YES;
            if (current != nil)
                [payload appendBytes:chunk length:length];
        }
        else if (memcmp(type, "fdAT", 4) == 0)
        {
            if (current == nil || length < 4 || OGSceneRead32(chunk) != sequence++)
                return NO;
            [payload appendBytes:chunk + 4 length:length - 4];
        }
        else if (memcmp(type, "IEND", 4) == 0)
        {
            if (length != 0)
                return NO;
            finished = YES;
            cursor += 12;
            break;
        }
        else if (!seenImage && (memcmp(type, "PLTE", 4) == 0 || memcmp(type, "tRNS", 4) == 0 ||
                  memcmp(type, "gAMA", 4) == 0 || memcmp(type, "sRGB", 4) == 0 ||
                  memcmp(type, "iCCP", 4) == 0 || memcmp(type, "cHRM", 4) == 0))
            [common appendBytes:input + cursor length:length + 12];
        cursor += length + 12;
    }
    if (!seenAnimation || !finished || cursor != _sourceData.length || current == nil || payload.length == 0 || _imageHeader == nil)
        return NO;
    current[@"bytes"] = [payload copy];
    [frames addObject:current];
    if (frames.count != declared)
        return NO;
    _commonChunks = common;
    _frames = frames;
    return YES;
}

- (BOOL)prepareGIF
{
    _gifSource = CGImageSourceCreateWithData((__bridge CFDataRef)_sourceData, NULL);
    if (_gifSource == NULL)
        return NO;
    NSUInteger count = CGImageSourceGetCount(_gifSource);
    if (count == 0 || count > 600)
        return NO;
    NSDictionary *global = (__bridge_transfer NSDictionary *)CGImageSourceCopyProperties(_gifSource, NULL);
    _sourceWidth = [global[(id)kCGImagePropertyPixelWidth] unsignedIntegerValue];
    _sourceHeight = [global[(id)kCGImagePropertyPixelHeight] unsignedIntegerValue];
    NSMutableArray *frames = [[NSMutableArray alloc] initWithCapacity:count];
    for (NSUInteger index = 0; index < count; index++)
    {
        NSDictionary *properties = (__bridge_transfer NSDictionary *)CGImageSourceCopyPropertiesAtIndex(_gifSource, index, NULL);
        if (index == 0 && (_sourceWidth == 0 || _sourceHeight == 0))
        {
            _sourceWidth = [properties[(id)kCGImagePropertyPixelWidth] unsignedIntegerValue];
            _sourceHeight = [properties[(id)kCGImagePropertyPixelHeight] unsignedIntegerValue];
        }
        NSDictionary *gif = properties[(id)kCGImagePropertyGIFDictionary];
        NSTimeInterval delay = MAX(.02, [gif[(id)kCGImagePropertyGIFUnclampedDelayTime] doubleValue] ?: [gif[(id)kCGImagePropertyGIFDelayTime] doubleValue]);
        _duration += delay;
        [frames addObject:@{ @"index": @(index), @"x": @0, @"y": @0,
                             @"width": @(_sourceWidth), @"height": @(_sourceHeight),
                             @"delay": @(delay), @"blend": @NO, @"dispose": @0 }];
    }
    _frames = frames;
    return _sourceWidth > 0 && _sourceHeight > 0 && _sourceWidth <= 8192 && _sourceHeight <= 8192;
}

- (CGImageRef)copyFrameImage:(NSDictionary *)frame
{
    NSUInteger targetSide = MAX(1, MIN(MAX(_width, _height), (NSUInteger)TGAnimatedStickerCurrentTier().maximumPixelSide));
    NSDictionary *options = @{ (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                               (id)kCGImageSourceCreateThumbnailWithTransform: @NO,
                               (id)kCGImageSourceThumbnailMaxPixelSize: @(targetSide) };
    if (_gifSource != NULL)
        return CGImageSourceCreateThumbnailAtIndex(_gifSource, [frame[@"index"] unsignedIntegerValue], (__bridge CFDictionaryRef)options);
    if (_isAPNG)
    {
        NSMutableData *png = [[NSMutableData alloc] initWithBytes:"\211PNG\r\n\032\n" length:8];
        uint8_t header[13];
        memcpy(header, _imageHeader.bytes, 13);
        OGSceneWrite32(header, [frame[@"width"] unsignedIntValue]);
        OGSceneWrite32(header + 4, [frame[@"height"] unsignedIntValue]);
        OGSceneAppendChunk(png, "IHDR", header, 13);
        [png appendData:_commonChunks];
        NSData *payload = frame[@"bytes"];
        OGSceneAppendChunk(png, "IDAT", payload.bytes, payload.length);
        OGSceneAppendChunk(png, "IEND", NULL, 0);
        CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)png, NULL);
        if (source == NULL)
            return NULL;
        CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
        CFRelease(source);
        return image;
    }
    NSData *payload = frame[@"bytes"];
    int width = 0, height = 0;
    if (!WebPGetInfo(payload.bytes, payload.length, &width, &height) || width <= 0 || height <= 0 ||
        width != [frame[@"width"] intValue] || height != [frame[@"height"] intValue])
        return NULL;
    NSUInteger scaledWidth = MAX(1, MIN((NSUInteger)width, (NSUInteger)ceil(width * _width / (double)_sourceWidth)));
    NSUInteger scaledHeight = MAX(1, MIN((NSUInteger)height, (NSUInteger)ceil(height * _height / (double)_sourceHeight)));
    NSMutableData *rgba = [[NSMutableData alloc] initWithLength:scaledWidth * scaledHeight * 4];
    WebPDecoderConfig configuration;
    if (!WebPInitDecoderConfig(&configuration))
        return NULL;
    configuration.options.use_scaling = 1;
    configuration.options.scaled_width = (int)scaledWidth;
    configuration.options.scaled_height = (int)scaledHeight;
    configuration.output.colorspace = MODE_RGBA;
    configuration.output.is_external_memory = 1;
    configuration.output.u.RGBA.rgba = rgba.mutableBytes;
    configuration.output.u.RGBA.stride = (int)(scaledWidth * 4);
    configuration.output.u.RGBA.size = rgba.length;
    VP8StatusCode status = WebPDecode(payload.bytes, payload.length, &configuration);
    WebPFreeDecBuffer(&configuration.output);
    if (status != VP8_STATUS_OK)
        return NULL;
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)rgba);
    CGColorSpaceRef colors = CGColorSpaceCreateDeviceRGB();
    CGImageRef image = CGImageCreate(scaledWidth, scaledHeight, 8, 32, scaledWidth * 4, colors,
                                     kCGImageAlphaLast | kCGBitmapByteOrder32Big, provider, NULL, false, kCGRenderingIntentDefault);
    CGColorSpaceRelease(colors);
    CGDataProviderRelease(provider);
    return image;
}

- (NSTimeInterval)duration
{
    return _duration;
}

- (bool)hasAlpha
{
    return true;
}

- (NSUInteger)memoryCost
{
    return _sourceData.length * 2 + _width * _height * 8;
}

- (bool)renderAtTime:(NSTimeInterval)time intoBGRA:(uint8_t *)pixels cancelled:(bool (^)(void))cancelled
{
    if (pixels == NULL || _context == NULL)
        return false;
    NSTimeInterval position = fmod(MAX(0, time), _duration);
    NSUInteger target = _frames.count - 1;
    for (NSUInteger index = 0; index < _frames.count; index++)
    {
        position -= [_frames[index][@"delay"] doubleValue];
        if (position < 0)
        {
            target = index;
            break;
        }
    }
    if ((NSInteger)target == _renderedIndex)
    {
        memcpy(pixels, _output.bytes, _output.length);
        return true;
    }
    if ((NSInteger)target < _renderedIndex)
    {
        CGContextClearRect(_context, CGRectMake(0, 0, _width, _height));
        if (_isWebP && (_background >> 24) != 0)
        {
            CGContextSetRGBFillColor(_context, ((_background >> 16) & 255) / 255.0,
                                     ((_background >> 8) & 255) / 255.0, (_background & 255) / 255.0,
                                     ((_background >> 24) & 255) / 255.0);
            CGContextFillRect(_context, CGRectMake(0, 0, _width, _height));
        }
        _renderedIndex = -1;
    }
    CGFloat scaleX = _width / (CGFloat)_sourceWidth;
    CGFloat scaleY = _height / (CGFloat)_sourceHeight;
    for (NSUInteger index = (NSUInteger)(_renderedIndex + 1); index <= target; index++)
    {
        if (cancelled != nil && cancelled())
            return false;
        NSDictionary *frame = _frames[index];
        CGRect rect = CGRectMake([frame[@"x"] doubleValue] * scaleX,
                                 (_sourceHeight - [frame[@"y"] doubleValue] - [frame[@"height"] doubleValue]) * scaleY,
                                 [frame[@"width"] doubleValue] * scaleX, [frame[@"height"] doubleValue] * scaleY);
        NSData *previous = [frame[@"dispose"] intValue] == 2 ? [_canvas copy] : nil;
        if (![frame[@"blend"] boolValue])
            CGContextClearRect(_context, rect);
        CGImageRef image = [self copyFrameImage:frame];
        if (image == NULL)
            return false;
        CGContextDrawImage(_context, rect, image);
        CGImageRelease(image);
        if (index == target)
            memcpy(_output.mutableBytes, _canvas.bytes, _canvas.length);
        NSInteger dispose = [frame[@"dispose"] integerValue];
        if (dispose == 1)
        {
            CGContextClearRect(_context, rect);
            if (_isWebP && (_background >> 24) != 0)
            {
                CGContextSetRGBFillColor(_context, ((_background >> 16) & 255) / 255.0,
                                         ((_background >> 8) & 255) / 255.0, (_background & 255) / 255.0,
                                         ((_background >> 24) & 255) / 255.0);
                CGContextFillRect(_context, rect);
            }
        }
        else if (dispose == 2 && previous != nil)
            memcpy(_canvas.mutableBytes, previous.bytes, previous.length);
        _renderedIndex = index;
    }
    memcpy(pixels, _output.bytes, _output.length);
    return true;
}

@end

#endif
