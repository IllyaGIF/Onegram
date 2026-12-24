#import "OGPluginImageCodec.h"

#include <stdlib.h>

#import "../Telegraph/TGWebPEncoder.h"
#import "../thirdparty/WebP.framework/Headers/decode.h"

static const NSUInteger OGPluginImageMaximumPixels = 16 * 1024 * 1024;

@implementation OGPluginImageCodec

+ (NSData *)pixelsFromWebPData:(NSData *)data
{
    int width = 0;
    int height = 0;
    if (!WebPGetInfo(data.bytes, data.length, &width, &height) || width <= 0 || height <= 0 || (NSUInteger)width > OGPluginImageMaximumPixels / (NSUInteger)height)
        return nil;
    NSMutableData *pixels = [NSMutableData dataWithLength:(NSUInteger)width * (NSUInteger)height * 4];
    if (pixels == nil || WebPDecodeRGBAInto(data.bytes, data.length, pixels.mutableBytes, pixels.length, width * 4) == NULL)
        return nil;
    return pixels;
}

+ (NSData *)webPDataFromPixels:(NSData *)pixels width:(NSInteger)width height:(NSInteger)height maximumSize:(NSUInteger)maximumSize
{
    if (width <= 0 || height <= 0 || width > 16383 || height > 16383 || pixels.length < (NSUInteger)width * (NSUInteger)height * 4)
        return nil;
    size_t size = 0;
    uint8_t *encoded = TGWebPEncodeRGBAWithSizeLimit(pixels.bytes, (int)width, (int)height, (int)width * 4, maximumSize, &size);
    if (encoded == NULL)
        return nil;
    if (size == 0)
    {
        free(encoded);
        return nil;
    }
    return [NSData dataWithBytesNoCopy:encoded length:size freeWhenDone:YES];
}

@end
