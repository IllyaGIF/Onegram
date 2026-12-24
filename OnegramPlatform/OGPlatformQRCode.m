#import "OGPlatformQRCode.h"
#include "../thirdparty/quirc/quirc.h"
#include "../thirdparty/qrcodegen/qrcodegen.h"
#include <math.h>

@interface OGPlatformQRCodeMatrix ()
{
    NSData *_modules;
}

@end

@implementation OGPlatformQRCodeMatrix

- (instancetype)initWithSize:(NSInteger)size modules:(NSData *)modules
{
    self = [super init];
    if (self != nil)
    {
        _size = size;
        _modules = modules;
    }
    return self;
}

- (bool)isDarkAtX:(NSInteger)x y:(NSInteger)y
{
    if (x < 0 || y < 0 || x >= _size || y >= _size)
        return false;
    return ((const uint8_t *)_modules.bytes)[y * _size + x] != 0;
}

@end

@implementation OGPlatformQRCodeDetection

- (instancetype)initWithPayload:(NSString *)payload corners:(const struct quirc_point *)corners
{
    self = [super init];
    if (self != nil)
    {
        _payload = payload;
        _topLeft = CGPointMake(corners[0].x, corners[0].y);
        _topRight = CGPointMake(corners[1].x, corners[1].y);
        _bottomRight = CGPointMake(corners[2].x, corners[2].y);
        _bottomLeft = CGPointMake(corners[3].x, corners[3].y);
    }
    return self;
}

@end

@interface OGPlatformQRCodeDetector ()
{
    struct quirc *_decoder;
    int _width;
    int _height;
}

@end

@implementation OGPlatformQRCodeDetector

- (void)dealloc
{
    if (_decoder != NULL)
        quirc_destroy(_decoder);
}

- (uint8_t *)beginWithWidth:(int)width height:(int)height
{
    if (_decoder == NULL)
    {
        _decoder = quirc_new();
        if (_decoder == NULL)
            return NULL;
    }
    if (width != _width || height != _height)
    {
        if (quirc_resize(_decoder, width, height) < 0)
        {
            _width = 0;
            _height = 0;
            return NULL;
        }
        _width = width;
        _height = height;
    }
    return quirc_begin(_decoder, NULL, NULL);
}

- (NSArray *)decodeCurrentBuffer
{
    quirc_end(_decoder);
    NSMutableArray *result = [[NSMutableArray alloc] init];
    int count = quirc_count(_decoder);
    for (int index = 0; index < count; index++)
    {
        struct quirc_code code;
        struct quirc_data data;
        quirc_extract(_decoder, index, &code);
        quirc_decode_error_t error = quirc_decode(&code, &data);
        if (error == QUIRC_ERROR_DATA_ECC)
        {
            quirc_flip(&code);
            error = quirc_decode(&code, &data);
        }
        if (error != QUIRC_SUCCESS || data.payload_len <= 0)
            continue;
        NSString *payload = [[NSString alloc] initWithBytes:data.payload length:(NSUInteger)data.payload_len encoding:NSUTF8StringEncoding];
        if (payload == nil)
            payload = [[NSString alloc] initWithBytes:data.payload length:(NSUInteger)data.payload_len encoding:NSISOLatin1StringEncoding];
        if (payload.length != 0)
            [result addObject:[[OGPlatformQRCodeDetection alloc] initWithPayload:payload corners:code.corners]];
    }
    return result;
}

- (NSArray *)detectInGrayscalePixels:(const uint8_t *)pixels width:(int)width height:(int)height bytesPerRow:(size_t)bytesPerRow
{
    if (pixels == NULL || width <= 0 || height <= 0)
        return @[];
    uint8_t *buffer = [self beginWithWidth:width height:height];
    if (buffer == NULL)
        return @[];
    for (int row = 0; row < height; row++)
        memcpy(buffer + (size_t)row * width, pixels + (size_t)row * bytesPerRow, (size_t)width);
    NSArray *detections = [self decodeCurrentBuffer];
    if (detections.count != 0)
        return detections;

    buffer = quirc_begin(_decoder, NULL, NULL);
    for (int row = 0; row < height; row++)
    {
        const uint8_t *source = pixels + (size_t)row * bytesPerRow;
        uint8_t *target = buffer + (size_t)row * width;
        for (int column = 0; column < width; column++)
            target[column] = (uint8_t)(255 - source[column]);
    }
    return [self decodeCurrentBuffer];
}

@end

OGPlatformQRCodeMatrix *OGPlatformQRCodeEncode(NSString *text, OGPlatformQRCodeCorrection correction)
{
    const char *utf8 = text.UTF8String;
    if (utf8 == NULL)
        return nil;
    uint8_t *code = malloc(qrcodegen_BUFFER_LEN_MAX);
    uint8_t *temp = malloc(qrcodegen_BUFFER_LEN_MAX);
    if (code == NULL || temp == NULL)
    {
        free(code);
        free(temp);
        return nil;
    }
    enum qrcodegen_Ecc ecc = qrcodegen_Ecc_MEDIUM;
    switch (correction)
    {
        case OGPlatformQRCodeCorrectionLow: ecc = qrcodegen_Ecc_LOW; break;
        case OGPlatformQRCodeCorrectionMedium: ecc = qrcodegen_Ecc_MEDIUM; break;
        case OGPlatformQRCodeCorrectionQuartile: ecc = qrcodegen_Ecc_QUARTILE; break;
        case OGPlatformQRCodeCorrectionHigh: ecc = qrcodegen_Ecc_HIGH; break;
    }
    OGPlatformQRCodeMatrix *matrix = nil;
    if (qrcodegen_encodeText(utf8, temp, code, ecc, qrcodegen_VERSION_MIN, qrcodegen_VERSION_MAX, qrcodegen_Mask_AUTO, false))
    {
        int size = qrcodegen_getSize(code);
        NSMutableData *modules = [[NSMutableData alloc] initWithLength:(NSUInteger)(size * size)];
        uint8_t *bytes = modules.mutableBytes;
        for (int y = 0; y < size; y++)
        {
            for (int x = 0; x < size; x++)
                bytes[y * size + x] = qrcodegen_getModule(code, x, y) ? 1 : 0;
        }
        matrix = [[OGPlatformQRCodeMatrix alloc] initWithSize:size modules:modules];
    }
    free(code);
    free(temp);
    return matrix;
}

NSArray *OGPlatformDetectQRCodes(UIImage *image)
{
    CGImageRef source = image.CGImage;
    if (source == NULL)
        return @[];
    size_t sourceWidth = CGImageGetWidth(source);
    size_t sourceHeight = CGImageGetHeight(source);
    if (sourceWidth == 0 || sourceHeight == 0)
        return @[];
    double scale = MIN(1.0, 1280.0 / MAX(sourceWidth, sourceHeight));
    int width = MAX(1, (int)floor(sourceWidth * scale));
    int height = MAX(1, (int)floor(sourceHeight * scale));
    NSMutableData *pixels = [[NSMutableData alloc] initWithLength:(NSUInteger)(width * height)];
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceGray();
    CGContextRef context = CGBitmapContextCreate(pixels.mutableBytes, width, height, 8, width, colorSpace, kCGImageAlphaNone);
    CGColorSpaceRelease(colorSpace);
    if (context == NULL)
        return @[];
    CGContextSetGrayFillColor(context, 1.0, 1.0);
    CGContextFillRect(context, CGRectMake(0, 0, width, height));
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), source);
    CGContextRelease(context);
    OGPlatformQRCodeDetector *detector = [[OGPlatformQRCodeDetector alloc] init];
    return [detector detectInGrayscalePixels:pixels.bytes width:width height:height bytesPerRow:(size_t)width];
}

NSString *OGPlatformReadQRCode(UIImage *image)
{
    NSArray *detections = OGPlatformDetectQRCodes(image);
    return detections.count == 0 ? nil : ((OGPlatformQRCodeDetection *)detections[0]).payload;
}
