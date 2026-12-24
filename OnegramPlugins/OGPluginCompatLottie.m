#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import "../Telegraph/TGAnimatedStickerFrames.h"

@interface OGPluginCompatLottie : NSObject

+ (NSDictionary *)infoForPath:(NSString *)path width:(NSInteger)width height:(NSInteger)height;
+ (NSData *)frameForPath:(NSString *)path width:(NSInteger)width height:(NSInteger)height index:(NSInteger)index;

@end

@implementation OGPluginCompatLottie

+ (NSString *)validatedPath:(NSString *)path width:(NSInteger)width height:(NSInteger)height
{
    if (![path isKindOfClass:[NSString class]] || ![path isAbsolutePath] || width < 1 || height < 1 || width > 1024 || height > 1024)
        return nil;
    NSString *resolved = OGPythonAuditReadablePath(path);
    if (resolved == nil)
        return nil;
    NSString *extension = [[resolved pathExtension] lowercaseString];
    if (![extension isEqualToString:@"tgs"] && ![extension isEqualToString:@"json"])
        return nil;
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:resolved error:NULL];
    if (attributes == nil || [attributes fileSize] > 12 * 1024 * 1024)
        return nil;
    return resolved;
}

+ (TGAnimatedStickerFrames *)framesForPath:(NSString *)path width:(NSInteger)width height:(NSInteger)height
{
    NSString *resolved = [self validatedPath:path width:width height:height];
    if (resolved == nil)
        return nil;
    NSString *key = [NSString stringWithFormat:@"%@:%ld:%ld", resolved, (long)width, (long)height];
    return [TGAnimatedStickerFrames framesWithKey:key filePath:resolved pixelSize:CGSizeMake(width, height)];
}

+ (NSDictionary *)infoForPath:(NSString *)path width:(NSInteger)width height:(NSInteger)height
{
    TGAnimatedStickerFrames *frames = [self framesForPath:path width:width height:height];
    if (frames == nil)
        return nil;
    CGImageRef poster = [frames copyPosterImage];
    if (poster == NULL)
        return nil;
    CGImageRelease(poster);
    NSUInteger count = [frames frameCount];
    if (count == 0 || frames.frameDuration <= 0)
        return nil;
    return @{ @"frames": @(count), @"fps": @(1.0 / frames.frameDuration), @"width": @(width), @"height": @(height) };
}

+ (NSData *)frameForPath:(NSString *)path width:(NSInteger)width height:(NSInteger)height index:(NSInteger)index
{
    TGAnimatedStickerFrames *frames = [self framesForPath:path width:width height:height];
    if (frames == nil || index < 0 || (NSUInteger)index >= [frames frameCount])
        return nil;
    CGImageRef image = [frames copyImageForFrame:(NSUInteger)index];
    if (image == NULL)
        return nil;
    NSMutableData *pixels = [NSMutableData dataWithLength:(NSUInteger)width * (NSUInteger)height * 4];
    if (pixels == nil)
    {
        CGImageRelease(image);
        return nil;
    }
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels.mutableBytes, (size_t)width, (size_t)height, 8, (size_t)width * 4,
                                                colorSpace, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(colorSpace);
    if (context == NULL)
    {
        CGImageRelease(image);
        return nil;
    }
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), image);
    CGContextRelease(context);
    CGImageRelease(image);
    return pixels;
}

@end

#endif
