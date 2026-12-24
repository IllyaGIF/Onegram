#import "TGOnegramPhotoEncoder.h"

#import <dlfcn.h>

#import "../OnegramRuntime/OGDeviceTier.h"

@implementation TGOnegramPhotoEncoder

+ (bool)usesMemoryBoundedEncoding
{
    return OGDeviceTierCurrent() == OGDeviceTierLow;
}

+ (dispatch_semaphore_t)encodingSemaphore
{
    static dispatch_semaphore_t semaphore = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        semaphore = dispatch_semaphore_create(1);
    });
    return semaphore;
}

+ (void)performEncoding:(void (^)(void))block
{
    if (block == nil)
        return;
    if (![self usesMemoryBoundedEncoding])
    {
        block();
        return;
    }
    dispatch_semaphore_t semaphore = [self encodingSemaphore];
    dispatch_semaphore_wait(semaphore, DISPATCH_TIME_FOREVER);
    @autoreleasepool
    {
        block();
    }
    dispatch_semaphore_signal(semaphore);
}

+ (UIImage *)downsampledImageAtPath:(NSString *)path maximumSide:(CGFloat)maximumSide
{
    typedef CFTypeRef (*TGImageSourceCreateWithURLFunction)(CFURLRef, CFDictionaryRef);
    typedef CFDictionaryRef (*TGImageSourceCopyPropertiesAtIndexFunction)(CFTypeRef, size_t, CFDictionaryRef);
    typedef CGImageRef (*TGImageSourceCreateThumbnailAtIndexFunction)(CFTypeRef, size_t, CFDictionaryRef);
    static TGImageSourceCreateWithURLFunction createWithURL = NULL;
    static TGImageSourceCopyPropertiesAtIndexFunction copyProperties = NULL;
    static TGImageSourceCreateThumbnailAtIndexFunction createThumbnail = NULL;
    static CFStringRef pixelWidthKey = NULL;
    static CFStringRef pixelHeightKey = NULL;
    static CFStringRef thumbnailAlwaysKey = NULL;
    static CFStringRef thumbnailTransformKey = NULL;
    static CFStringRef shouldCacheKey = NULL;
    static CFStringRef thumbnailMaxPixelSizeKey = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        void *handle = dlopen("/System/Library/Frameworks/ImageIO.framework/ImageIO", RTLD_LAZY);
        if (handle == NULL)
            return;
        createWithURL = (TGImageSourceCreateWithURLFunction)dlsym(handle, "CGImageSourceCreateWithURL");
        copyProperties = (TGImageSourceCopyPropertiesAtIndexFunction)dlsym(handle, "CGImageSourceCopyPropertiesAtIndex");
        createThumbnail = (TGImageSourceCreateThumbnailAtIndexFunction)dlsym(handle, "CGImageSourceCreateThumbnailAtIndex");
        CFStringRef *symbol = NULL;
        if ((symbol = (CFStringRef *)dlsym(handle, "kCGImagePropertyPixelWidth")) != NULL)
            pixelWidthKey = *symbol;
        if ((symbol = (CFStringRef *)dlsym(handle, "kCGImagePropertyPixelHeight")) != NULL)
            pixelHeightKey = *symbol;
        if ((symbol = (CFStringRef *)dlsym(handle, "kCGImageSourceCreateThumbnailFromImageAlways")) != NULL)
            thumbnailAlwaysKey = *symbol;
        if ((symbol = (CFStringRef *)dlsym(handle, "kCGImageSourceCreateThumbnailWithTransform")) != NULL)
            thumbnailTransformKey = *symbol;
        if ((symbol = (CFStringRef *)dlsym(handle, "kCGImageSourceShouldCache")) != NULL)
            shouldCacheKey = *symbol;
        if ((symbol = (CFStringRef *)dlsym(handle, "kCGImageSourceThumbnailMaxPixelSize")) != NULL)
            thumbnailMaxPixelSizeKey = *symbol;
    });
    if (path.length == 0 || maximumSide < 1.0f)
        return nil;
    if (createWithURL == NULL || copyProperties == NULL || createThumbnail == NULL || pixelWidthKey == NULL || pixelHeightKey == NULL || thumbnailAlwaysKey == NULL || thumbnailTransformKey == NULL || shouldCacheKey == NULL || thumbnailMaxPixelSizeKey == NULL)
        return nil;
    CFTypeRef source = createWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
    if (source == NULL)
        return nil;
    NSDictionary *properties = (__bridge_transfer NSDictionary *)copyProperties(source, 0, NULL);
    CGFloat width = [properties[(__bridge id)pixelWidthKey] floatValue];
    CGFloat height = [properties[(__bridge id)pixelHeightKey] floatValue];
    CGFloat side = MIN(maximumSide, MAX(width, height));
    if (side < 1.0f)
    {
        CFRelease(source);
        return nil;
    }
    NSDictionary *options = @{
        (__bridge id)thumbnailAlwaysKey: @true,
        (__bridge id)thumbnailTransformKey: @true,
        (__bridge id)shouldCacheKey: @false,
        (__bridge id)thumbnailMaxPixelSizeKey: @((NSInteger)side)
    };
    CGImageRef imageRef = createThumbnail(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    if (imageRef == NULL)
        return nil;
    UIImage *image = [[UIImage alloc] initWithCGImage:imageRef];
    CGImageRelease(imageRef);
    return image;
}

@end
