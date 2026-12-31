#import "TGMediaAssetLegacyImageSignals.h"

#if __IPHONE_OS_VERSION_MIN_REQUIRED < 80000

#import "LegacyComponentsInternal.h"

#import <AssetsLibrary/AssetsLibrary.h>
#if !defined(ONEGRAM_ARMV6)
#import <ImageIO/ImageIO.h>
#endif

#import "TGMediaAsset.h"
#import "TGImageUtils.h"

#if defined(ONEGRAM_ARMV6)
static UIImageOrientation TGMediaAssetLegacyImageOrientation(ALAssetOrientation orientation)
{
    switch (orientation)
    {
        case ALAssetOrientationDown:
            return UIImageOrientationDown;
        case ALAssetOrientationLeft:
            return UIImageOrientationLeft;
        case ALAssetOrientationRight:
            return UIImageOrientationRight;
        case ALAssetOrientationUpMirrored:
            return UIImageOrientationUpMirrored;
        case ALAssetOrientationDownMirrored:
            return UIImageOrientationDownMirrored;
        case ALAssetOrientationLeftMirrored:
            return UIImageOrientationLeftMirrored;
        case ALAssetOrientationRightMirrored:
            return UIImageOrientationRightMirrored;
        case ALAssetOrientationUp:
        default:
            return UIImageOrientationUp;
    }
}

static UIImage *TGMediaAssetLegacyImageForRepresentation(ALAssetRepresentation *representation, TGMediaAssetImageType imageType, CGSize maximumSize)
{
    if (representation == nil)
        return nil;

    if (imageType == TGMediaAssetImageTypeScreen)
    {
        CGImageRef imageRef = representation.fullScreenImage;
        if (imageRef != NULL)
        {
            UIImage *image = [UIImage imageWithCGImage:imageRef];
            if (maximumSize.width > 0.0f && maximumSize.height > 0.0f)
            {
                CGSize targetSize = TGFitSize(image.size, maximumSize);
                if (targetSize.width < image.size.width || targetSize.height < image.size.height)
                    image = TGScaleImageToPixelSize(image, targetSize);
            }
            return image;
        }
    }

    CGImageRef imageRef = representation.fullResolutionImage;
    if (imageRef == NULL)
        imageRef = representation.fullScreenImage;
    if (imageRef == NULL)
        return nil;

    UIImage *image = [UIImage imageWithCGImage:imageRef scale:1.0f orientation:TGMediaAssetLegacyImageOrientation(representation.orientation)];
    if (maximumSize.width > 0.0f && maximumSize.height > 0.0f)
    {
        CGSize targetSize = TGFitSize(image.size, maximumSize);
        if (targetSize.width < image.size.width || targetSize.height < image.size.height)
            image = TGScaleImageToPixelSize(image, targetSize);
    }
    return image;
}
#endif

static SSignal *TGMediaAssetLegacyImageSignal(UIImage *image)
{
    return image == nil ? [SSignal fail:nil] : [SSignal single:image];
}

@implementation TGMediaAssetLegacyImageSignals

+ (SSignal *)imageForAsset:(TGMediaAsset *)asset imageType:(TGMediaAssetImageType)imageType size:(CGSize)size allowNetworkAccess:(bool)__unused allowNetworkAccess
{
    if (imageType == TGMediaAssetImageTypeFastScreen)
    {
        SSignal *thumbnailSignal = [[self imageForAsset:asset imageType:TGMediaAssetImageTypeAspectRatioThumbnail size:CGSizeZero] catch:^SSignal *(__unused id error)
        {
            return [SSignal complete];
        }];
        return [thumbnailSignal then:[self imageForAsset:asset imageType:TGMediaAssetImageTypeScreen size:size]];
    }
    
    switch (imageType)
    {
        case TGMediaAssetImageTypeThumbnail:
        {
            CGImageRef thumbnail = TGMediaAssetLegacyThumbnail(asset.backingLegacyAsset);
            return TGMediaAssetLegacyImageSignal(thumbnail == NULL ? nil : [UIImage imageWithCGImage:thumbnail]);
        }
            break;
            
        case TGMediaAssetImageTypeAspectRatioThumbnail:
        {
            return TGMediaAssetLegacyImageSignal(TGMediaAssetLegacyAspectRatioThumbnailImage(asset.backingLegacyAsset));
        }
            break;
            
        case TGMediaAssetImageTypeScreen:
        case TGMediaAssetImageTypeFullSize:
        {
            if (imageType == TGMediaAssetImageTypeScreen && asset.isVideo)
                return TGMediaAssetLegacyImageSignal([UIImage imageWithCGImage:asset.backingLegacyAsset.defaultRepresentation.fullScreenImage]);
            
            if (imageType == TGMediaAssetImageTypeFullSize)
                size = TGMediaAssetImageLegacySizeLimit;
            
#if defined(ONEGRAM_ARMV6)
            return [[[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
            {
                ALAssetRepresentation *representation = asset.backingLegacyAsset.defaultRepresentation;
                UIImage *image = TGMediaAssetLegacyImageForRepresentation(representation, imageType, size);
                if (image != nil)
                {
                    [subscriber putNext:image];
                    [subscriber putCompletion];
                }
                else
                {
                    [subscriber putError:nil];
                }
                return nil;
            }] startOn:[self _processingQueue]];
#else
            return [[[[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
            {
                ALAssetRepresentation *representation = asset.backingLegacyAsset.defaultRepresentation;
                CGDataProviderDirectCallbacks callbacks =
                {
                    .version = 0,
                    .getBytePointer = NULL,
                    .releaseBytePointer = NULL,
                    .getBytesAtPosition = TGGetAssetBytesCallback,
                    .releaseInfo = TGReleaseAssetCallback,
                };
                
                CGDataProviderRef provider = CGDataProviderCreateDirect((void *)CFBridgingRetain(representation), representation.size, &callbacks);
                CGImageSourceRef source = CGImageSourceCreateWithDataProvider(provider, NULL);
                
                CGImageRef imageRef = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)@
                {
                    (NSString *)kCGImageSourceCreateThumbnailFromImageAlways : @(YES),
                    (NSString *)kCGImageSourceThumbnailMaxPixelSize : @((NSInteger)MAX(size.width, size.height)),
                    (NSString *)kCGImageSourceCreateThumbnailWithTransform : @(YES)
                });
                
                if (source != NULL)
                    CFRelease(source);
                
                if (provider != NULL)
                    CFRelease(provider);
                
                NSMutableDictionary *result = [[NSMutableDictionary alloc] init];
                if (imageRef != nil && representation != nil)
                {
                    result[@"imageRef"] = (__bridge id)(imageRef);
                    result[@"representation"] = representation;
                    
                    [subscriber putNext:result];
                    [subscriber putCompletion];
                }
                else
                {
                    [subscriber putError:nil];
                }
                
                return [[SBlockDisposable alloc] initWithBlock:^
                {
                    if (imageRef != NULL)
                        CFRelease(imageRef);
                }];
            }] mapToSignal:^SSignal *(NSDictionary *result)
            {
                return [self _editedImageWithCGImage:(__bridge CGImageRef)(result[@"imageRef"]) representation:result[@"representation"]];
            }] startOn:[self _processingQueue]];
#endif
        }
            break;
            
        default:
            break;
    }
    
    return [SSignal fail:nil];
}

+ (SSignal *)livePhotoForAsset:(TGMediaAsset *)asset
{
    return [SSignal fail:nil];
}

+ (SSignal *)imageDataForAsset:(TGMediaAsset *)asset allowNetworkAccess:(bool)__unused allowNetworkAccess
{
    return [[[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        ALAssetRepresentation *representation = asset.backingLegacyAsset.defaultRepresentation;
        NSUInteger size = (NSUInteger)representation.size;
        void *bytes = malloc(size);
        for (NSUInteger offset = 0; offset < size; )
        {
            NSError *error = nil;
            offset += [representation getBytes:bytes + offset fromOffset:(long long)offset length:256 * 1024 error:&error];
            if (error != nil)
            {
                free(bytes);
                [subscriber putError:nil];
                return nil;
            }
        }
        
        NSData *imageData = [[NSData alloc] initWithBytesNoCopy:bytes length:size freeWhenDone:true];
        NSArray *fileNameComponents = [representation.url.absoluteString.lastPathComponent componentsSeparatedByString:@"?"];
        NSString *fileName = fileNameComponents.firstObject;
        
        TGMediaAssetImageData *data = [[TGMediaAssetImageData alloc] init];
        data.fileName = fileName;
        data.fileUTI = representation.UTI;
        data.imageData = imageData;
        
        [subscriber putNext:data];
        [subscriber putCompletion];
        
        return nil;
    }] startOn:[self _processingQueue]];
}

+ (SSignal *)imageMetadataForAsset:(TGMediaAsset *)asset
{
    return [SSignal single:asset.backingLegacyAsset.defaultRepresentation.metadata];
}

+ (SSignal *)imageMetadataWithAsset:(TGMediaAsset *)asset
{
    return [self imageMetadataForAsset:asset];
}

+ (SSignal *)fileAttributesForAsset:(TGMediaAsset *)asset
{
    return [[[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        ALAssetRepresentation *representation = asset.backingLegacyAsset.defaultRepresentation;
        NSArray *fileNameComponents = [representation.url.absoluteString.lastPathComponent componentsSeparatedByString:@"?"];
        NSString *fileName = fileNameComponents.firstObject;
        NSString *fileUTI = representation.UTI;
        
        TGMediaAssetImageFileAttributes *attributes = [[TGMediaAssetImageFileAttributes alloc] init];
        attributes.fileName = fileName;
        attributes.fileUTI = fileUTI;
        attributes.dimensions = TGMediaAssetLegacyRepresentationDimensions(representation);
        attributes.fileSize = (NSUInteger)representation.size;
        
        [subscriber putNext:attributes];
        [subscriber putCompletion];
        
        return nil;
    }] startOn:[self _processingQueue]];
}

+ (void)startCachingImagesForAssets:(NSArray *)__unused assets imageType:(TGMediaAssetImageType)__unused imageType size:(CGSize)__unused size
{

}

+ (void)stopCachingImagesForAssets:(NSArray *)__unused assets imageType:(TGMediaAssetImageType)__unused imageType size:(CGSize)__unused size
{

}

+ (void)stopCachingImagesForAllAssets
{

}

+ (SSignal *)saveUncompressedVideoForAsset:(TGMediaAsset *)asset toPath:(NSString *)path allowNetworkAccess:(bool)__unused allowNetworkAccess
{
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        NSOutputStream *os = [[NSOutputStream alloc] initToFileAtPath:path append:false];
        [os open];
        
        ALAssetRepresentation *representation = asset.backingLegacyAsset.defaultRepresentation;
        long long size = representation.size;
        
        uint8_t buf[128 * 1024];
        for (long long offset = 0; offset < size; offset += 128 * 1024)
        {
            long long batchSize = MIN(128 * 1024, size - offset);
            NSUInteger readBytes = [representation getBytes:buf fromOffset:offset length:(NSUInteger)batchSize error:nil];
            [os write:buf maxLength:readBytes];
        }
        
        [os close];
        
        NSArray *fileNameComponents = [representation.url.absoluteString.lastPathComponent componentsSeparatedByString:@"?"];
        NSString *fileName = fileNameComponents.firstObject;
        
        [subscriber putNext:fileName];
        [subscriber putCompletion];
        
        return nil;
    }];
}

+ (SSignal *)playerItemForVideoAsset:(TGMediaAsset *)asset
{
    Class playerItemClass = NSClassFromString(@"AVPlayerItem");
    SEL selector = NSSelectorFromString(@"playerItemWithURL:");
    if (playerItemClass == Nil || ![playerItemClass respondsToSelector:selector])
        return [SSignal fail:nil];

    id (*implementation)(id, SEL, NSURL *) = (id (*)(id, SEL, NSURL *))[playerItemClass methodForSelector:selector];
    id playerItem = implementation(playerItemClass, selector, asset.url);
    return playerItem == nil ? [SSignal fail:nil] : [SSignal single:playerItem];
}

+ (SSignal *)avAssetForVideoAsset:(TGMediaAsset *)asset allowNetworkAccess:(bool)__unused allowNetworkAccess
{
    Class assetClass = NSClassFromString(@"AVURLAsset");
    SEL selector = NSSelectorFromString(@"URLAssetWithURL:options:");
    if (assetClass == Nil || ![assetClass respondsToSelector:selector])
        return [SSignal fail:nil];

    id (*implementation)(id, SEL, NSURL *, NSDictionary *) = (id (*)(id, SEL, NSURL *, NSDictionary *))[assetClass methodForSelector:selector];
    id avAsset = implementation(assetClass, selector, asset.url, nil);
    return avAsset == nil ? [SSignal fail:nil] : [SSignal single:avAsset];
}

+ (bool)usesPhotoFramework
{
    return false;
}

#if !defined(ONEGRAM_ARMV6)
+ (SSignal *)_editedImageWithCGImage:(CGImageRef)cgImage representation:(ALAssetRepresentation *)representation
{
    UIImage *sourceImage = cgImage != NULL ? [UIImage imageWithCGImage:cgImage] : nil;
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        CGImageRef cgImage = sourceImage.CGImage;
        if (cgImage == NULL)
        {
            [subscriber putError:nil];
            return nil;
        }
        if (NSClassFromString(@"CIContext") == Nil || NSClassFromString(@"CIImage") == Nil)
        {
            UIImage *image = [UIImage imageWithCGImage:cgImage];
            if (image != nil)
            {
                [subscriber putNext:image];
                [subscriber putCompletion];
            }
            else
            {
                [subscriber putError:nil];
            }
            return nil;
        }

        NSError *error = nil;
        CGSize originalImageSize = CGSizeMake([representation.metadata[@"PixelWidth"] floatValue], [representation.metadata[@"PixelHeight"] floatValue]);
        
        NSData *xmpData = [representation.metadata[@"AdjustmentXMP"] dataUsingEncoding:NSUTF8StringEncoding];
        
        CIContext *context = [CIContext contextWithOptions:iosMajorVersion() <= 6 ? @{kCIContextUseSoftwareRenderer: @YES} : nil];
        
        CIImage *ciImage = [CIImage imageWithCGImage:cgImage];
        NSArray *filterArray = nil;
        
        if (iosMajorVersion() >= 6 &&
            [CIFilter respondsToSelector:@selector(filterArrayFromSerializedXMP:inputImageExtent:error:)])
        {
            filterArray = [CIFilter filterArrayFromSerializedXMP:xmpData
                                                inputImageExtent:ciImage.extent
                                                           error:&error];
        }
        if ((originalImageSize.width != CGImageGetWidth(cgImage)) || (originalImageSize.height != CGImageGetHeight(cgImage)))
        {
            CGFloat zoom = MIN(originalImageSize.width / CGImageGetWidth(cgImage), originalImageSize.height / CGImageGetHeight(cgImage));
            
            bool hasTranslation = false;
            bool hasCrop = false;
            
            for (CIFilter *filter in filterArray)
            {
                if ([filter.name isEqualToString:@"CIAffineTransform"] && !hasTranslation)
                {
                    hasTranslation = true;
                    CGAffineTransform t = [[filter valueForKey:@"inputTransform"] CGAffineTransformValue];
                    t.tx /= zoom;
                    t.ty /= zoom;
                    [filter setValue:[NSValue valueWithCGAffineTransform:t] forKey:@"inputTransform"];
                }
                
                if ([filter.name isEqualToString:@"CICrop"] && !hasCrop)
                {
                    hasCrop = true;
                    CGRect r = [[filter valueForKey:@"inputRectangle"] CGRectValue];
                    r.origin.x /= zoom;
                    r.origin.y /= zoom;
                    r.size.width /= zoom;
                    r.size.height /= zoom;
                    [filter setValue:[NSValue valueWithCGRect:r] forKey:@"inputRectangle"];
                }
            }
        }
        
        for (CIFilter *filter in filterArray)
        {
            [filter setValue:ciImage forKey:kCIInputImageKey];
            ciImage = [filter outputImage];
        }
        
        CGImageRef editedImage = [context createCGImage:ciImage fromRect:ciImage.extent];
        UIImage *resultImage = editedImage != NULL ? [UIImage imageWithCGImage:editedImage] : nil;
        if (editedImage != NULL)
            CGImageRelease(editedImage);
        
        if (error == nil && resultImage != nil)
        {
            [subscriber putNext:resultImage];
            [subscriber putCompletion];
        }
        else
        {
            [subscriber putError:error];
        }
        
        return nil;
    }];
}
#endif

+ (SQueue *)_processingQueue
{
    static dispatch_once_t onceToken;
    static SQueue *queue;
    dispatch_once(&onceToken, ^
    {
        queue = [[SQueue alloc] init];
    });
    return queue;
}

static size_t TGGetAssetBytesCallback(void *info, void *buffer, off_t position, size_t count)
{
    ALAssetRepresentation *rep = (__bridge id)info;
    
    NSError *error = nil;
    size_t countRead = [rep getBytes:(uint8_t *)buffer fromOffset:position length:count error:&error];
    
    if (countRead == 0 && error)
        TGLegacyLog(@"error occured while reading an asset: %@", error);
    
    return countRead;
}

static void TGReleaseAssetCallback(void *info)
{
    CFRelease(info);
}

@end

#endif
