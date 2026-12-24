

#import "UIImage+ImageEffects.h"

#import "../../OnegramPlatform/OGPlatformGraphics.h"

#if !defined(ONEGRAM_ARMV6)
#import <Accelerate/Accelerate.h>
#endif
#import <float.h>


@implementation UIImage (ImageEffects)

- (UIImage *)applyScreenshotEffect
{
    UIColor *tintColor = [UIColor colorWithWhite:1.0f alpha:0.3f];
    return [self applyBlurWithRadius:10 tintColor:tintColor saturationDeltaFactor:1.8f maskImage:nil];
}

- (UIImage *)applyLightEffect
{
    UIColor *tintColor = [UIColor colorWithWhite:1.0f alpha:0.3f];
    return [self applyBlurWithRadius:20 tintColor:tintColor saturationDeltaFactor:1.8f maskImage:nil];
}


- (UIImage *)applyExtraLightEffect
{
    UIColor *tintColor = [UIColor colorWithWhite:0.97f alpha:0.82f];
    return [self applyBlurWithRadius:20.0f tintColor:tintColor saturationDeltaFactor:1.8f maskImage:nil];
}


- (UIImage *)applyDarkEffect
{
    UIColor *tintColor = [UIColor colorWithWhite:0.11f alpha:0.73f];
    return [self applyBlurWithRadius:20.0f tintColor:tintColor saturationDeltaFactor:1.8f maskImage:nil];
}


- (UIImage *)applyTintEffectWithColor:(UIColor *)tintColor
{
    const CGFloat EffectColorAlpha = 0.6f;
    UIColor *effectColor = tintColor;
    size_t componentCount = CGColorGetNumberOfComponents(tintColor.CGColor);
    const CGFloat *components = CGColorGetComponents(tintColor.CGColor);
    if (components != NULL && componentCount == 2) {
        effectColor = [UIColor colorWithWhite:components[0] alpha:EffectColorAlpha];
    }
    else if (components != NULL && componentCount >= 4) {
        effectColor = [UIColor colorWithRed:components[0] green:components[1] blue:components[2] alpha:EffectColorAlpha];
    }
    return [self applyBlurWithRadius:10 tintColor:effectColor saturationDeltaFactor:-1.0 maskImage:nil];
}


- (UIImage *)applyBlurWithRadius:(CGFloat)blurRadius tintColor:(UIColor *)tintColor saturationDeltaFactor:(CGFloat)saturationDeltaFactor maskImage:(UIImage *)maskImage
{
    if (self.size.width < 1 || self.size.height < 1) {
        NSLog (@"*** error: invalid size: (%.2f x %.2f). Both dimensions must be >= 1: %@", self.size.width, self.size.height, self);
        return nil;
    }
    if (!self.CGImage) {
        NSLog (@"*** error: image must be backed by a CGImage: %@", self);
        return nil;
    }
    if (maskImage && !maskImage.CGImage) {
        NSLog (@"*** error: maskImage must be backed by a CGImage: %@", maskImage);
        return nil;
    }

    CGRect imageRect = { CGPointZero, self.size };
    UIImage *effectImage = self;
    
    BOOL hasBlur = blurRadius > __FLT_EPSILON__;
    BOOL hasSaturationChange = fabs(saturationDeltaFactor - 1.) > __FLT_EPSILON__;
    if (hasBlur || hasSaturationChange) {
        UIGraphicsBeginImageContextWithOptions(self.size, NO, [[UIScreen mainScreen] scale]);
        CGContextRef effectInContext = UIGraphicsGetCurrentContext();
        CGContextScaleCTM(effectInContext, 1.0, -1.0);
        CGContextTranslateCTM(effectInContext, 0, -self.size.height);
        CGContextDrawImage(effectInContext, imageRect, self.CGImage);

#if defined(ONEGRAM_ARMV6)
        OGPlatformARGB8888Buffer effectInBuffer;
#else
        vImage_Buffer effectInBuffer;
#endif
        effectInBuffer.data     = CGBitmapContextGetData(effectInContext);
        effectInBuffer.width    = CGBitmapContextGetWidth(effectInContext);
        effectInBuffer.height   = CGBitmapContextGetHeight(effectInContext);
        effectInBuffer.rowBytes = CGBitmapContextGetBytesPerRow(effectInContext);
    
        UIGraphicsBeginImageContextWithOptions(self.size, NO, [[UIScreen mainScreen] scale]);
        CGContextRef effectOutContext = UIGraphicsGetCurrentContext();
#if defined(ONEGRAM_ARMV6)
        OGPlatformARGB8888Buffer effectOutBuffer;
#else
        vImage_Buffer effectOutBuffer;
#endif
        effectOutBuffer.data     = CGBitmapContextGetData(effectOutContext);
        effectOutBuffer.width    = CGBitmapContextGetWidth(effectOutContext);
        effectOutBuffer.height   = CGBitmapContextGetHeight(effectOutContext);
        effectOutBuffer.rowBytes = CGBitmapContextGetBytesPerRow(effectOutContext);

        if (hasBlur) {
            CGFloat inputRadius = blurRadius * [[UIScreen mainScreen] scale];
            NSUInteger radius = (NSUInteger)(CGFloor(inputRadius * 3.0f * ((CGFloat)sqrt(2 * M_PI)) / 4 + 0.5f));
            if (radius % 2 != 1) {
                radius += 1;
            }
#if defined(ONEGRAM_ARMV6)
            OGPlatformBoxConvolveARGB8888(&effectInBuffer, &effectOutBuffer, radius, radius);
            OGPlatformBoxConvolveARGB8888(&effectOutBuffer, &effectInBuffer, radius, radius);
            OGPlatformBoxConvolveARGB8888(&effectInBuffer, &effectOutBuffer, radius, radius);
#else
            if (iosMajorVersion() < 5)
            {
                OGPlatformARGB8888Buffer input = {effectInBuffer.data, effectInBuffer.width, effectInBuffer.height, effectInBuffer.rowBytes};
                OGPlatformARGB8888Buffer output = {effectOutBuffer.data, effectOutBuffer.width, effectOutBuffer.height, effectOutBuffer.rowBytes};
                OGPlatformBoxConvolveARGB8888(&input, &output, radius, radius);
                OGPlatformBoxConvolveARGB8888(&output, &input, radius, radius);
                OGPlatformBoxConvolveARGB8888(&input, &output, radius, radius);
            }
            else
            {
                vImageBoxConvolve_ARGB8888(&effectInBuffer, &effectOutBuffer, NULL, 0, 0, (uint32_t)radius, (uint32_t)radius, 0, kvImageEdgeExtend);
                vImageBoxConvolve_ARGB8888(&effectOutBuffer, &effectInBuffer, NULL, 0, 0, (uint32_t)radius, (uint32_t)radius, 0, kvImageEdgeExtend);
                vImageBoxConvolve_ARGB8888(&effectInBuffer, &effectOutBuffer, NULL, 0, 0, (uint32_t)radius, (uint32_t)radius, 0, kvImageEdgeExtend);
            }
#endif
        }
        BOOL effectImageBuffersAreSwapped = NO;
        if (hasSaturationChange) {
            CGFloat s = saturationDeltaFactor;
            CGFloat floatingPointSaturationMatrix[] = {
                0.0722f + 0.9278f * s,  0.0722f - 0.0722f * s,  0.0722f - 0.0722f * s,  0,
                0.7152f - 0.7152f * s,  0.7152f + 0.2848f * s,  0.7152f - 0.7152f * s,  0,
                0.2126f - 0.2126f * s,  0.2126f - 0.2126f * s,  0.2126f + 0.7873f * s,  0,
                                  0,                    0,                    0,  1,
            };
            const int32_t divisor = 256;
            NSUInteger matrixSize = sizeof(floatingPointSaturationMatrix)/sizeof(floatingPointSaturationMatrix[0]);
            int16_t saturationMatrix[matrixSize];
            for (NSUInteger i = 0; i < matrixSize; ++i) {
                saturationMatrix[i] = (int16_t)CGRound(floatingPointSaturationMatrix[i] * divisor);
            }
            if (hasBlur) {
#if defined(ONEGRAM_ARMV6)
                OGPlatformSaturateBGRA8888(&effectOutBuffer, &effectInBuffer, saturationDeltaFactor);
#else
                if (iosMajorVersion() < 5)
                {
                    OGPlatformARGB8888Buffer input = {effectOutBuffer.data, effectOutBuffer.width, effectOutBuffer.height, effectOutBuffer.rowBytes};
                    OGPlatformARGB8888Buffer output = {effectInBuffer.data, effectInBuffer.width, effectInBuffer.height, effectInBuffer.rowBytes};
                    OGPlatformSaturateBGRA8888(&input, &output, saturationDeltaFactor);
                }
                else
                    vImageMatrixMultiply_ARGB8888(&effectOutBuffer, &effectInBuffer, saturationMatrix, divisor, NULL, NULL, kvImageNoFlags);
#endif
                effectImageBuffersAreSwapped = YES;
            }
            else {
#if defined(ONEGRAM_ARMV6)
                OGPlatformSaturateBGRA8888(&effectInBuffer, &effectOutBuffer, saturationDeltaFactor);
#else
                if (iosMajorVersion() < 5)
                {
                    OGPlatformARGB8888Buffer input = {effectInBuffer.data, effectInBuffer.width, effectInBuffer.height, effectInBuffer.rowBytes};
                    OGPlatformARGB8888Buffer output = {effectOutBuffer.data, effectOutBuffer.width, effectOutBuffer.height, effectOutBuffer.rowBytes};
                    OGPlatformSaturateBGRA8888(&input, &output, saturationDeltaFactor);
                }
                else
                    vImageMatrixMultiply_ARGB8888(&effectInBuffer, &effectOutBuffer, saturationMatrix, divisor, NULL, NULL, kvImageNoFlags);
#endif
            }
        }
        if (!effectImageBuffersAreSwapped)
            effectImage = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();

        if (effectImageBuffersAreSwapped)
            effectImage = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    }

    UIGraphicsBeginImageContextWithOptions(self.size, NO, [[UIScreen mainScreen] scale]);
    CGContextRef outputContext = UIGraphicsGetCurrentContext();
    CGContextScaleCTM(outputContext, 1.0, -1.0);
    CGContextTranslateCTM(outputContext, 0, -self.size.height);

    CGContextDrawImage(outputContext, imageRect, self.CGImage);

    if (hasBlur) {
        CGContextSaveGState(outputContext);
        if (maskImage) {
            CGContextClipToMask(outputContext, imageRect, maskImage.CGImage);
        }
        CGContextDrawImage(outputContext, imageRect, effectImage.CGImage);
        CGContextRestoreGState(outputContext);
    }

    if (tintColor) {
        CGContextSaveGState(outputContext);
        CGContextSetFillColorWithColor(outputContext, tintColor.CGColor);
        CGContextFillRect(outputContext, imageRect);
        CGContextRestoreGState(outputContext);
    }

    UIImage *outputImage = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();

    return outputImage;
}


@end
