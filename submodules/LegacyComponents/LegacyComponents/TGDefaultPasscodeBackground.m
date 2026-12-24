#import "TGDefaultPasscodeBackground.h"

#import "LegacyComponentsInternal.h"
#import "TGColor.h"

#import <UIKit/UIKit.h>

@interface TGDefaultPasscodeBackground ()
{
    CGSize _size;
    UIImage *_backgroundImage;
}

@end

static UIColor *TGDefaultPasscodeBackgroundShade(UIColor *color, CGFloat factor)
{
    CGColorRef cgColor = color.CGColor;
    size_t count = CGColorGetNumberOfComponents(cgColor);
    const CGFloat *components = CGColorGetComponents(cgColor);
    if (components == NULL || count < 2)
        return color;
    if (count < 4)
        return [UIColor colorWithWhite:components[0] * factor alpha:1.0f];
    return [UIColor colorWithRed:components[0] * factor green:components[1] * factor blue:components[2] * factor alpha:1.0f];
}

@implementation TGDefaultPasscodeBackground

- (instancetype)initWithSize:(CGSize)size
{
    self = [super init];
    if (self != nil)
    {
        _size = size;
        
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(8.0f, _size.height), true, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        
        UIColor *accentColor = TGAccentColor();
        CGColorRef colors[2] = {
            CGColorRetain(TGDefaultPasscodeBackgroundShade(accentColor, 0.72f).CGColor),
            CGColorRetain(TGDefaultPasscodeBackgroundShade(accentColor, 0.45f).CGColor)
        };
        
        CFArrayRef colorsArray = CFArrayCreate(kCFAllocatorDefault, (const void **)&colors, 2, NULL);
        CGFloat locations[2] = {0.0f, 1.0f};
        
        CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
        CGGradientRef gradient = CGGradientCreateWithColors(colorSpace, colorsArray, (CGFloat const *)&locations);
        
        CFRelease(colorsArray);
        CFRelease(colors[0]);
        CFRelease(colors[1]);
        
        CGColorSpaceRelease(colorSpace);
        
        if (context != NULL)
        {
            CGContextDrawLinearGradient(context, gradient, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, _size.height), 0);
        }

        CGGradientRelease(gradient);
        
        UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
        _backgroundImage = image;
        UIGraphicsEndImageContext();
    }
    return self;
}

- (CGSize)size
{
    return _size;
}

- (UIImage *)backgroundImage
{
    return _backgroundImage;
}

- (UIImage *)foregroundImage
{
    static UIImage *image = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(1.0f, 1.0f), false, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(context, UIColorRGBA(0xffffff, 0.5f).CGColor);
        CGContextFillRect(context, CGRectMake(0.0f, 0.0f, 1.0f, 1.0f));
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return image;
}

@end
