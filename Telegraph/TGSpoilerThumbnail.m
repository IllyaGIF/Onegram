#import "TGSpoilerThumbnail.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageViewCountContentProperty.h"

static const CGFloat TGSpoilerThumbnailSampleSide = 5.0f;
static const CGFloat TGSpoilerThumbnailCornerCrop = 0.15f;
static const int TGSpoilerThumbnailSpeckleCount = 26;

@implementation TGSpoilerThumbnail

+ (bool)coversMessage:(TGMessage *)message
{
    return message.contentProperties[TGMessageMediaSpoilerContentPropertyKey] != nil;
}

+ (SSignal *)coveredThumbnailSignal:(SSignal *)thumbnailSignal size:(CGSize)size cornerRadius:(CGFloat)cornerRadius
{
    return [thumbnailSignal map:^id(id image)
    {
        return [image isKindOfClass:[UIImage class]] ? [self coveredImage:image size:size cornerRadius:cornerRadius] : image;
    }];
}

+ (UIImage *)sampleOfImage:(UIImage *)image
{
    CGFloat side = TGSpoilerThumbnailSampleSide;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), true, 1.0f);
    CGContextSetInterpolationQuality(UIGraphicsGetCurrentContext(), kCGInterpolationMedium);
    [image drawInRect:CGRectInset(CGRectMake(0.0f, 0.0f, side, side), -side * TGSpoilerThumbnailCornerCrop, -side * TGSpoilerThumbnailCornerCrop)];
    UIImage *sample = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return sample;
}

+ (UIImage *)coveredImage:(UIImage *)image size:(CGSize)size cornerRadius:(CGFloat)cornerRadius
{
    UIImage *sample = [self sampleOfImage:image];
    CGRect bounds = CGRectMake(0.0f, 0.0f, size.width, size.height);
    
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    [[UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:cornerRadius] addClip];
    CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    [sample drawInRect:CGRectInset(bounds, -size.width / TGSpoilerThumbnailSampleSide / 2.0f, -size.height / TGSpoilerThumbnailSampleSide / 2.0f)];
    
    uint32_t seed = 0x5eed1u;
    for (int i = 0; i < TGSpoilerThumbnailSpeckleCount; i++)
    {
        seed = seed * 1103515245u + 12345u;
        CGFloat x = size.width * (CGFloat)((seed >> 8) % 100) / 100.0f;
        seed = seed * 1103515245u + 12345u;
        CGFloat y = size.height * (CGFloat)((seed >> 8) % 100) / 100.0f;
        seed = seed * 1103515245u + 12345u;
        CGFloat alpha = 0.4f + (CGFloat)((seed >> 8) % 50) / 100.0f;
        CGContextSetFillColorWithColor(context, [UIColor colorWithWhite:1.0f alpha:alpha].CGColor);
        CGContextFillEllipseInRect(context, CGRectMake(x, y, 1.0f, 1.0f));
    }
    
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return result;
}

@end
