#import "TGMessageImageAdditionalDataView.h"
#import "TGMessageImageViewTimestampView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGStaticBackdropAreaData.h"
#import "../OnegramPlatform/OGMemoryCache.h"

static CGSize TGMessageImageAdditionalDataSize(NSString *text, CGFloat maxWidth)
{
    CGSize textSize = TGMessageImageTimestampTextSize(text);
    return CGSizeMake(MIN(CGCeil(textSize.width) + 11.0f, maxWidth), CGCeil(textSize.height));
}

static void TGMessageImageAdditionalDataDraw(CGContextRef context, NSString *text, UIColor *textColor, UIColor *backgroundColor, CGSize contentSize)
{
    CGRect backgroundRect = CGRectMake(0.0f, 0.0f, contentSize.width, 18.0f);
    CGContextBeginPath(context);
    CGContextAddEllipseInRect(context, CGRectMake(0.0f, 0.0f, backgroundRect.size.height, backgroundRect.size.height));
    CGContextAddRect(context, CGRectMake(backgroundRect.size.height / 2.0f, 0.0f, backgroundRect.size.width - backgroundRect.size.height, backgroundRect.size.height));
    CGContextAddEllipseInRect(context, CGRectMake(backgroundRect.size.width - backgroundRect.size.height, 0.0f, backgroundRect.size.height, backgroundRect.size.height));
    CGContextClip(context);
    
    CGContextSetFillColorWithColor(context, backgroundColor.CGColor);
    CGContextFillRect(context, backgroundRect);
    
    CGContextSetFillColorWithColor(context, textColor.CGColor);
    [text drawInRect:CGRectMake(6.0f, 2.5f, contentSize.width - 11.0f, contentSize.height) withFont:TGSystemFontOfSize(11.0f) lineBreakMode:NSLineBreakByTruncatingTail];
}

static UIImage *TGMessageImageAdditionalDataImage(NSString *text, UIColor *textColor, UIColor *backgroundColor, CGSize contentSize, bool render)
{
    static OGMemoryCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[OGMemoryCache alloc] initWithCountLimit:64 costLimit:OGMemoryCacheBudget(1024 * 1024)];
    });
    
    NSArray *key = @[text ?: @"", textColor, backgroundColor, @(contentSize.width)];
    UIImage *image = [cache objectForKey:key];
    if (image != nil || !render)
        return image;
    
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(contentSize.width, 18.0f), false, 0.0f);
    TGMessageImageAdditionalDataDraw(UIGraphicsGetCurrentContext(), text, textColor, backgroundColor, contentSize);
    image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (image != nil)
        [cache setObject:image forKey:key cost:CGImageGetBytesPerRow(image.CGImage) * CGImageGetHeight(image.CGImage)];
    return image;
}

@interface TGMessageImageAdditionalDataView ()
{
    TGStaticBackdropAreaData *_backdropArea;
    NSString *_text;
    NSTextAlignment _textAlignment;
    UIColor *_timestampColor;
    UIColor *_timestampTextColor;
}

@end

@implementation TGMessageImageAdditionalDataView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.opaque = false;
        _textAlignment = NSTextAlignmentLeft;
        _timestampColor = UIColorRGBA(0x000000, 0.4f);
        _timestampTextColor = [UIColor whiteColor];
    }
    return self;
}

- (void)setBackdropArea:(TGStaticBackdropAreaData *)backdropArea transitionDuration:(NSTimeInterval)__unused transitionDuration
{
    if (_backdropArea != backdropArea)
    {
        _backdropArea = backdropArea;
        [self setNeedsDisplay];
    }
}

- (void)setTimestampColor:(UIColor *)timestampColor
{
    if (timestampColor == nil)
        timestampColor = UIColorRGBA(0x000000, 0.4f);
    
    if (_timestampColor != timestampColor)
    {
        _timestampColor = timestampColor;
        [self setNeedsDisplay];
    }
}

- (void)setTimestampTextColor:(UIColor *)timestampTextColor
{
    if (timestampTextColor == nil)
        timestampTextColor = [UIColor whiteColor];
    
    if (_timestampTextColor != timestampTextColor)
    {
        _timestampTextColor = timestampTextColor;
        [self setNeedsDisplay];
    }
}

- (void)setText:(NSString *)text
{
    if (!TGStringCompare(_text, text))
    {
        _text = text;
        [self setNeedsDisplay];
    }
}

- (void)setTextAlignment:(NSTextAlignment)textAlignment
{
    if (_textAlignment != textAlignment)
    {
        _textAlignment = textAlignment;
        [self setNeedsDisplay];
    }
}

+ (void)prepareText:(NSString *)text textColor:(UIColor *)textColor backgroundColor:(UIColor *)backgroundColor maxWidth:(CGFloat)maxWidth
{
    CGSize contentSize = TGMessageImageAdditionalDataSize(text, maxWidth);
    if (contentSize.width >= 1.0f)
        TGMessageImageAdditionalDataImage(text, textColor ?: [UIColor whiteColor], backgroundColor ?: UIColorRGBA(0x000000, 0.4f), contentSize, true);
}

- (void)drawRect:(CGRect)__unused rect
{
    CGFloat width = self.frame.size.width;
    CGSize contentSize = TGMessageImageAdditionalDataSize(_text, width);
    if (contentSize.width < 1.0f)
        return;
    
    CGFloat x = 0.0f;
    if (_textAlignment == NSTextAlignmentCenter)
        x = floor((width - contentSize.width) / 2.0f);
    
    UIImage *image = TGMessageImageAdditionalDataImage(_text, _timestampTextColor, _timestampColor, contentSize, false);
    if (image != nil)
    {
        [image drawAtPoint:CGPointMake(x, 0.0f)];
        return;
    }
    
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextTranslateCTM(context, x, 0.0f);
    TGMessageImageAdditionalDataDraw(context, _text, _timestampTextColor, _timestampColor, contentSize);
}

@end
