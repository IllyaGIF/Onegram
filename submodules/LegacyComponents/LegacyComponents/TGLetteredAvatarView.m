#import "LegacyComponentsGlobals.h"
#import "TGLetteredAvatarView.h"
#import "OGPlatformVersion.h"

#import "LegacyComponentsInternal.h"
#import "TGFont.h"
#import "TGImageUtils.h"
#import "../../../OnegramPlatform/OGMemoryCache.h"
#import "../../../OnegramRuntime/OGRuntime.h"

#import "TGImageManager.h"
#import "TGGradientLabel.h"

#import <libkern/OSAtomic.h>

@interface TGLetteredAvatarRoundedImageKey : NSObject <NSCopying>
{
@public
    UIImage *_image;
    CGFloat _radius;
}
@end

@implementation TGLetteredAvatarRoundedImageKey

- (id)copyWithZone:(NSZone *)__unused zone
{
    return self;
}

- (NSUInteger)hash
{
    return (NSUInteger)(uintptr_t)(__bridge void *)_image ^ (NSUInteger)lrintf(_radius * 64.0f);
}

- (BOOL)isEqual:(id)object
{
    if (object == self)
        return true;
    if (![object isKindOfClass:[TGLetteredAvatarRoundedImageKey class]])
        return false;
    TGLetteredAvatarRoundedImageKey *other = object;
    return other->_image == _image && other->_radius == _radius;
}

@end

static NSData *TGLetteredAvatarCornerMask(size_t width, size_t height, CGFloat radius)
{
    static OGMemoryCache *masks = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        masks = [[OGMemoryCache alloc] initWithCountLimit:8 costLimit:256 * 1024];
    });
    NSString *key = [[NSString alloc] initWithFormat:@"%lu:%lu:%.3f", (unsigned long)width, (unsigned long)height, radius];
    NSData *mask = [masks objectForKey:key];
    if (mask != nil)
        return mask;

    NSMutableData *coverage = [[NSMutableData alloc] initWithLength:width * height];
    CGContextRef context = CGBitmapContextCreate(coverage.mutableBytes, width, height, 8, width, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
    if (context == NULL)
        return nil;
    CGContextAddPath(context, [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.0f, 0.0f, width, height) cornerRadius:radius].CGPath);
    CGContextSetGrayFillColor(context, 0.0f, 1.0f);
    CGContextFillPath(context);
    CGContextRelease(context);
    [masks setObject:coverage forKey:key cost:coverage.length];
    return coverage;
}

static UIImage *TGLetteredAvatarMaskedImage(UIImage *image, CGFloat radius)
{
    CGImageRef source = image.CGImage;
    if (iosMajorVersion() < 4 || source == NULL || image.imageOrientation != UIImageOrientationUp)
        return nil;
    CGFloat scale = image.scale;
    size_t width = CGImageGetWidth(source);
    size_t height = CGImageGetHeight(source);
    if (width == 0 || height == 0 || width > 512 || height > 512)
        return nil;
    NSData *mask = TGLetteredAvatarCornerMask(width, height, radius * scale);
    if (mask == nil)
        return nil;

    size_t bytesPerRow = width * 4;
    NSMutableData *pixels = [[NSMutableData alloc] initWithLength:bytesPerRow * height];
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels.mutableBytes, width, height, 8, bytesPerRow, colorSpace, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    if (context == NULL)
    {
        CGColorSpaceRelease(colorSpace);
        return nil;
    }
    CGContextSetBlendMode(context, kCGBlendModeCopy);
    CGContextDrawImage(context, CGRectMake(0.0f, 0.0f, width, height), source);
    CGContextRelease(context);

    const uint8_t *coverage = (const uint8_t *)mask.bytes;
    uint32_t *pixel = (uint32_t *)pixels.mutableBytes;
    for (size_t index = 0; index < width * height; index++)
    {
        uint32_t alpha = coverage[index];
        if (alpha == 255)
            continue;
        uint32_t value = pixel[index];
        uint32_t even = (value & 0x00ff00ff) * alpha + 0x00800080;
        uint32_t odd = ((value >> 8) & 0x00ff00ff) * alpha + 0x00800080;
        even = ((even + ((even >> 8) & 0x00ff00ff)) >> 8) & 0x00ff00ff;
        odd = (odd + ((odd >> 8) & 0x00ff00ff)) & 0xff00ff00;
        pixel[index] = even | odd;
    }

    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)pixels);
    CGImageRef result = provider == NULL ? NULL : CGImageCreate(width, height, 8, 32, bytesPerRow, colorSpace, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little, provider, NULL, false, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(colorSpace);
    if (result == NULL)
        return nil;
    UIImage *masked = [UIImage imageWithCGImage:result scale:scale orientation:UIImageOrientationUp];
    CGImageRelease(result);
    return masked;
}

static UIImage *TGLetteredAvatarRoundedImage(UIImage *image, CGFloat radius, CGSize boundsSize)
{
    if (image == nil || radius <= 0.0f || image.size.width < 1.0f || image.size.height < 1.0f)
        return image;
    CGFloat imageRadius = boundsSize.width > 1.0f ? radius * image.size.width / boundsSize.width : radius;
    TGLetteredAvatarRoundedImageKey *key = [[TGLetteredAvatarRoundedImageKey alloc] init];
    key->_image = image;
    key->_radius = imageRadius;
    static OGMemoryCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[OGMemoryCache alloc] initWithCountLimit:192 costLimit:OGMemoryCacheBudget((OGRuntimeSingleCoreDevice() ? 12 : 4) * 1024 * 1024)];
    });
    UIImage *rounded = [cache objectForKey:key];
    if (rounded != nil)
        return rounded;

    rounded = TGLetteredAvatarMaskedImage(image, imageRadius);
    if (rounded == nil)
    {
        UIGraphicsBeginImageContextWithOptions(image.size, false, image.scale);
        CGContextRef context = UIGraphicsGetCurrentContext();
        if (context == NULL)
        {
            UIGraphicsEndImageContext();
            return image;
        }
        CGRect rect = CGRectMake(0.0f, 0.0f, image.size.width, image.size.height);
        [[UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:imageRadius] addClip];
        [image drawInRect:rect];
        rounded = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    }
    if (rounded == nil)
        return image;

    uint64_t cost = (uint64_t)CGImageGetBytesPerRow(rounded.CGImage) * CGImageGetHeight(rounded.CGImage);
    if (image.CGImage != NULL)
        cost += (uint64_t)CGImageGetBytesPerRow(image.CGImage) * CGImageGetHeight(image.CGImage);
    [cache setObject:rounded forKey:key cost:(NSUInteger)MIN((uint64_t)NSUIntegerMax, cost)];
    return rounded;
}

static volatile CGFloat TGLetteredAvatarCornerRoundness = -1.0f;
static volatile int32_t TGLetteredAvatarCornerRoundnessGeneration = 0;

@interface TGLetteredAvatarView ()
{
    TGGradientLabel *_label;
    
    UIFont *_singleFont;
    UIFont *_doubleFont;
    bool _usingSingleFont;
    CGFloat _singleSize;
    CGFloat _doubleSize;

    bool _roundsImage;
    UIImage *_sourceImage;
    bool _imageIsCircular;
    CGSize _roundedBoundsSize;
    int32_t _roundedGeneration;
}

@end

@implementation TGLetteredAvatarView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        if (iosMajorVersion() >= 11)
            self.accessibilityIgnoresInvertColors = true;
        
        _label = [[TGGradientLabel alloc] init];
        _label.backgroundColor = [UIColor clearColor];
        [self addSubview:_label];
        self.layer.cornerRadius = 7.0f;
        _roundsImage = true;
   }
    return self;
}

- (void)setSingleFontSize:(CGFloat)singleFontSize doubleFontSize:(CGFloat)doubleFontSize useBoldFont:(bool)__unused useBoldFont
{
    if (ABS(singleFontSize - _singleSize) < FLT_EPSILON && ABS(doubleFontSize - _doubleSize) < FLT_EPSILON)
        return;
    
    _singleSize = singleFontSize;
    _doubleSize = doubleFontSize;
    
    _singleFont = [TGFont roundedFontOfSize:singleFontSize];
    _doubleFont = _singleFont;
}

- (void)loadImage:(UIImage *)image
{
    _label.hidden = true;
    
    [super loadImage:image];
}

- (void)loadProcessedImage:(UIImage *)image filter:(NSString *)filter
{
    _label.hidden = true;
    
    [super loadProcessedImage:image filter:filter];
}

- (void)displayImage:(UIImage *)image processedWithFilter:(NSString *)filter
{
    _imageIsCircular = [filter hasPrefix:@"circle:"];
    [self setSourceImage:image];
}

static NSString *TGLetteredAvatarStyledFilter(NSString *filter)
{
    if (TGCurrentInterfaceStyle() != 1 || ![filter hasPrefix:@"circle:"])
        return filter;
    return [@"scale:" stringByAppendingString:[filter substringFromIndex:@"circle:".length]];
}

- (void)loadImage:(NSString *)url filter:(NSString *)filter placeholder:(UIImage *)placeholder forceFade:(bool)forceFade
{
    _label.hidden = true;
    
    [super loadImage:url filter:TGLetteredAvatarStyledFilter(filter) placeholder:placeholder forceFade:forceFade];
}

- (void)loadCachedImage:(NSString *)url filter:(NSString *)filter placeholder:(UIImage *)placeholder
{
    [super loadCachedImage:url filter:TGLetteredAvatarStyledFilter(filter) placeholder:placeholder];
}

static bool isEmojiCharacter(NSString *singleChar)
{
    const unichar high = [singleChar characterAtIndex:0];
    
    if (0xd800 <= high && high <= 0xdbff && singleChar.length >= 2)
    {
        const unichar low = [singleChar characterAtIndex:1];
        const int codepoint = ((high - 0xd800) * 0x400) + (low - 0xdc00) + 0x10000;
        
        return (0x1d000 <= codepoint && codepoint <= 0x1f77f);
    }
    
    return (0x2100 <= high && high <= 0x27bf);
}

static NSString *TGLetteredAvatarCleanedUpString(NSString *string)
{
    NSMutableString *__block buffer = [NSMutableString stringWithCapacity:string.length];
    
    [string enumerateSubstringsInRange:NSMakeRange(0, string.length)
                               options:NSStringEnumerationByComposedCharacterSequences
                            usingBlock: ^(NSString* substring, __unused NSRange substringRange, __unused NSRange enclosingRange, __unused BOOL* stop)
     {
         [buffer appendString:isEmojiCharacter(substring) ? @"" : substring];
     }];
    
    return buffer;
}

static NSString *TGLetteredAvatarUserLetters(NSString *firstName, NSString *lastName)
{
    NSString *cleanFirstName = TGLetteredAvatarCleanedUpString(firstName);
    NSString *cleanLastName = TGLetteredAvatarCleanedUpString(lastName);
    
    if (cleanFirstName.length != 0 && cleanLastName.length != 0)
        return [[NSString alloc] initWithFormat:@"%@\u200B%@", [cleanFirstName substringToIndex:1], [cleanLastName substringToIndex:1]];
    else if (cleanFirstName.length != 0)
        return [cleanFirstName substringToIndex:1];
    else if (cleanLastName.length != 0)
        return [cleanLastName substringToIndex:1];
    return @" ";
}

static NSString *TGLetteredAvatarTitleLetters(NSString *title)
{
    NSString *cleanTitle = TGLetteredAvatarCleanedUpString(title);
    return cleanTitle.length >= 1 ? [cleanTitle substringToIndex:1] : @" ";
}

+ (void)prepareLettersForFirstName:(NSString *)firstName lastName:(NSString *)lastName fontSize:(CGFloat)fontSize height:(CGFloat)height
{
    if (TGCurrentInterfaceStyle() != 0)
        return;
    [TGGradientLabel prepareText:TGLetteredAvatarUserLetters(firstName, lastName) font:[TGFont roundedFontOfSize:fontSize] textColor:[UIColor whiteColor] height:height];
}

+ (void)prepareLettersForTitle:(NSString *)title fontSize:(CGFloat)fontSize height:(CGFloat)height
{
    if (TGCurrentInterfaceStyle() != 0)
        return;
    [TGGradientLabel prepareText:TGLetteredAvatarTitleLetters(title) font:[TGFont roundedFontOfSize:fontSize] textColor:[UIColor whiteColor] height:height];
}

- (void)setFirstName:(NSString *)firstName lastName:(NSString *)lastName
{
    if (!_label.hidden)
    {
        _label.text = TGLetteredAvatarUserLetters(firstName, lastName);
        
        [_label sizeToFit];
        CGSize labelSize = _label.frame.size;
        CGSize boundsSize = self.bounds.size;
        labelSize.height = boundsSize.height;
        _label.frame = CGRectMake(TGRetinaFloor((boundsSize.width - labelSize.width) / 2.0f), CGFloor((boundsSize.height - labelSize.height) / 2.0f), labelSize.width, labelSize.height);
    }
}

- (void)setTitle:(NSString *)title
{
    _label.text = TGLetteredAvatarTitleLetters(title);
    
    [_label sizeToFit];
    [self setNeedsLayout];
}

- (void)setTitleNeedsDisplay
{
    if (!_label.hidden)
        [_label setNeedsDisplay];
}

+ (NSString *)userPlaceholderUriWithSize:(CGSize)size uid:(int64_t)uid
{
    return [[NSString alloc] initWithFormat:@"placeholder://?type=user-avatar&w=%d&h=%d&uid=%" PRId64 "", (int)size.width, (int)size.height, uid];
}

+ (NSString *)groupPlaceholderUriWithSize:(CGSize)size conversationId:(int64_t)conversationId
{
    return [[NSString alloc] initWithFormat:@"placeholder://?type=group-avatar&w=%d&h=%d&cid=%" PRId64 "", (int)size.width, (int)size.height, conversationId];
}

- (void)loadSavedMessagesWithSize:(CGSize)size placeholder:(UIImage *)placeholder
{
    _label.text = @"";
    
    NSString *placeholderUri = [[NSString alloc] initWithFormat:@"placeholder://?type=saved-messages&w=%d&h=%d" PRId32 "", (int)size.width, (int)size.height];
    if (!TGStringCompare([self currentUrl], placeholderUri))
        [super loadImage:placeholderUri filter:nil placeholder:placeholder];
    
    _label.hidden = true;
}

- (void)loadUserPlaceholderWithSize:(CGSize)size uid:(int64_t)uid firstName:(NSString *)firstName lastName:(NSString *)lastName placeholder:(UIImage *)placeholder
{
    _label.font = _doubleFont;
    _usingSingleFont = false;
    
    _label.text = TGLetteredAvatarUserLetters(firstName, lastName);
    
    _label.textColor = [UIColor whiteColor];
    
    [_label sizeToFit];
    [self setNeedsLayout];
    
    NSString *placeholderUri = [TGLetteredAvatarView userPlaceholderUriWithSize:size uid:uid];
    if (!TGStringCompare([self currentUrl], placeholderUri))
        [super loadImage:placeholderUri filter:nil placeholder:placeholder];
    
    _label.hidden = (TGCurrentInterfaceStyle() != 0);
}

typedef struct
{
    int top;
    int bottom;
} TGGradientColors;

- (void)loadGroupPlaceholderWithSize:(CGSize)size conversationId:(int64_t)conversationId title:(NSString *)title placeholder:(UIImage *)placeholder
{
    _label.font = _singleFont;
    _usingSingleFont = true;
    
    _label.text = TGLetteredAvatarTitleLetters(title);
    
    if (conversationId == 0)
        _label.textColor = [UIColor whiteColor];
    else
        _label.textColor = [UIColor whiteColor];
    
    [_label sizeToFit];
    CGSize labelSize = _label.frame.size;
    CGSize boundsSize = self.bounds.size;
    labelSize.height = boundsSize.height;
    _label.frame = CGRectMake(TGRetinaFloor((boundsSize.width - labelSize.width) / 2.0f), CGFloor((boundsSize.height - labelSize.height) / 2.0f), labelSize.width, labelSize.height);
    
    [super loadImage:[TGLetteredAvatarView groupPlaceholderUriWithSize:size conversationId:conversationId] filter:nil placeholder:placeholder];
    
    _label.hidden = (TGCurrentInterfaceStyle() != 0);
}

+ (void)prewarmImage:(UIImage *)image cornerRadius:(CGFloat)cornerRadius boundsSize:(CGSize)boundsSize
{
    TGLetteredAvatarRoundedImage(image, [self effectiveCornerRadius:cornerRadius boundsSize:boundsSize], boundsSize);
}

+ (void)setCornerRoundness:(CGFloat)roundness
{
    CGFloat value = roundness < 0.0f ? -1.0f : MIN(1.0f, roundness);
    if (value == TGLetteredAvatarCornerRoundness)
        return;
    TGLetteredAvatarCornerRoundness = value;
    OSAtomicIncrement32Barrier(&TGLetteredAvatarCornerRoundnessGeneration);
}

+ (CGFloat)cornerRoundness
{
    return TGLetteredAvatarCornerRoundness;
}

+ (CGFloat)effectiveCornerRadius:(CGFloat)cornerRadius boundsSize:(CGSize)boundsSize
{
    CGFloat roundness = TGLetteredAvatarCornerRoundness;
    CGFloat side = MIN(boundsSize.width, boundsSize.height);
    if (roundness < 0.0f && cornerRadius > 0.0f && cornerRadius < side * 0.45f && TGCurrentInterfaceStyle() == 1)
        return side >= 64.0f ? CGCeil(side * 0.14f) : MAX(3.0f, CGFloor(side * 0.1f));
    if (roundness < 0.0f || cornerRadius <= 0.0f)
        return cornerRadius;
    return side * roundness / 2.0f;
}

- (UIImage *)roundedImageForImage:(UIImage *)image
{
    return _roundsImage && !_imageIsCircular ? TGLetteredAvatarRoundedImage(image, [TGLetteredAvatarView effectiveCornerRadius:self.layer.cornerRadius boundsSize:self.bounds.size], self.bounds.size) : image;
}

- (void (^)(UIImage *))displayImagePrewarm
{
    if (!_roundsImage || iosMajorVersion() < 4 || [self.currentFilter hasPrefix:@"circle:"])
        return nil;
    CGSize boundsSize = self.bounds.size;
    CGFloat radius = [TGLetteredAvatarView effectiveCornerRadius:self.layer.cornerRadius boundsSize:boundsSize];
    return ^(UIImage *image)
    {
        TGLetteredAvatarRoundedImage(image, radius, boundsSize);
    };
}

- (void)setImage:(UIImage *)image
{
    _imageIsCircular = false;
    [self setSourceImage:image];
}

- (void)setSourceImage:(UIImage *)image
{
    _sourceImage = image;
    _roundedBoundsSize = self.bounds.size;
    _roundedGeneration = TGLetteredAvatarCornerRoundnessGeneration;
    [super setImage:[self roundedImageForImage:image]];
}

- (UIImage *)currentImage
{
    return self.image != nil ? _sourceImage : nil;
}

- (void)refreshRoundedImage
{
    if (_sourceImage == nil)
        return;
    _roundedBoundsSize = self.bounds.size;
    _roundedGeneration = TGLetteredAvatarCornerRoundnessGeneration;
    [super setImage:[self roundedImageForImage:_sourceImage]];
}

- (bool)roundedImageIsStale
{
    return _sourceImage != nil && (_roundedGeneration != TGLetteredAvatarCornerRoundnessGeneration || !CGSizeEqualToSize(_roundedBoundsSize, self.bounds.size));
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (self.window != nil && [self roundedImageIsStale])
        [self refreshRoundedImage];
}

- (void)setClipsToBounds:(BOOL)clipsToBounds
{
    [super setClipsToBounds:false];
    if (_roundsImage != (bool)clipsToBounds)
    {
        _roundsImage = clipsToBounds;
        [self refreshRoundedImage];
    }
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    if ([self roundedImageIsStale])
        [self refreshRoundedImage];
    
    CGSize labelSize = _label.frame.size;
    CGSize boundsSize = self.bounds.size;
    labelSize.height = boundsSize.height;
    _label.frame = CGRectMake(TGScreenPixelFloor((boundsSize.width - labelSize.width) / 2.0f), TGScreenPixelFloor((boundsSize.height - labelSize.height) / 2.0f), labelSize.width, labelSize.height);
}

@end
