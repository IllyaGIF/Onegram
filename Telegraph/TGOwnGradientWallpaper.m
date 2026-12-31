#import "TGOwnGradientWallpaper.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCloudThemeWallpaper.h"

const NSUInteger TGOwnGradientMaximumColorCount = 4;

static NSString *const TGOwnGradientRecentKey = @"onegramOwnGradientWallpapers";
static const NSUInteger TGOwnGradientRecentLimit = 12;
static const int32_t TGOwnGradientMaximumPercent = 100;
static const CGFloat TGOwnGradientMinimumTransition = 0.004f;
static const CGFloat TGOwnGradientSmoothFalloff = 4.0f;
static const CGFloat TGOwnGradientSharpFalloff = 40.0f;
static const size_t TGOwnGradientBlendWidth = 60;

static void TGOwnGradientDrawLinear(CGContextRef context, CGSize size, NSArray *colors, CGFloat angle, CGFloat softness)
{
    CGFloat components[8];
    for (NSUInteger index = 0; index < 2; index++)
    {
        uint32_t rgb = [colors[index] unsignedIntValue];
        components[index * 4] = ((rgb >> 16) & 0xff) / 255.0f;
        components[index * 4 + 1] = ((rgb >> 8) & 0xff) / 255.0f;
        components[index * 4 + 2] = (rgb & 0xff) / 255.0f;
        components[index * 4 + 3] = 1.0f;
    }
    CGFloat transition = MAX(TGOwnGradientMinimumTransition, softness);
    CGFloat locations[2] = {0.5f - transition / 2.0f, 0.5f + transition / 2.0f};
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGGradientRef gradient = CGGradientCreateWithColorComponents(colorSpace, components, locations, 2);
    CGColorSpaceRelease(colorSpace);
    
    CGPoint direction = CGPointMake(-sin(angle), cos(angle));
    CGFloat length = (fabs(direction.x) * size.width + fabs(direction.y) * size.height) / 2.0f;
    CGPoint start = CGPointMake(size.width / 2.0f - direction.x * length, size.height / 2.0f - direction.y * length);
    CGPoint end = CGPointMake(size.width / 2.0f + direction.x * length, size.height / 2.0f + direction.y * length);
    CGContextDrawLinearGradient(context, gradient, start, end, kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(gradient);
}

static void TGOwnGradientDrawBlend(CGSize size, NSArray *colors, CGFloat angle, CGFloat softness)
{
    static const CGFloat positions[4][2] = {{0.80f, 0.10f}, {0.35f, 0.25f}, {0.20f, 0.90f}, {0.65f, 0.75f}};
    
    NSUInteger count = MIN(colors.count, TGOwnGradientMaximumColorCount);
    CGFloat points[4][2];
    CGFloat rgb[4][3];
    for (NSUInteger index = 0; index < count; index++)
    {
        CGFloat offsetX = positions[index][0] - 0.5f;
        CGFloat offsetY = positions[index][1] - 0.5f;
        points[index][0] = 0.5f + offsetX * cos(angle) - offsetY * sin(angle);
        points[index][1] = 0.5f + offsetX * sin(angle) + offsetY * cos(angle);
        uint32_t color = [colors[index] unsignedIntValue];
        rgb[index][0] = (color >> 16) & 0xff;
        rgb[index][1] = (color >> 8) & 0xff;
        rgb[index][2] = color & 0xff;
    }
    
    size_t width = TGOwnGradientBlendWidth;
    size_t height = (size_t)MAX(1.0f, CGFloor(width * size.height / size.width));
    size_t bytesPerRow = width * 4;
    NSMutableData *data = [[NSMutableData alloc] initWithLength:bytesPerRow * height];
    uint8_t *pixels = data.mutableBytes;
    CGFloat falloff = TGOwnGradientSharpFalloff + (TGOwnGradientSmoothFalloff - TGOwnGradientSharpFalloff) * softness;
    for (size_t y = 0; y < height; y++)
    {
        for (size_t x = 0; x < width; x++)
        {
            CGFloat pixelX = (x + 0.5f) / width;
            CGFloat pixelY = (y + 0.5f) / height;
            CGFloat closeness[4];
            CGFloat closest = 0.0f;
            for (NSUInteger index = 0; index < count; index++)
            {
                CGFloat distanceX = pixelX - points[index][0];
                CGFloat distanceY = pixelY - points[index][1];
                closeness[index] = MAX(0.001f, 1.5f - sqrt(distanceX * distanceX + distanceY * distanceY));
                closest = MAX(closest, closeness[index]);
            }
            CGFloat weightSum = 0.0f;
            CGFloat red = 0.0f, green = 0.0f, blue = 0.0f;
            for (NSUInteger index = 0; index < count; index++)
            {
                CGFloat weight = pow(closeness[index] / closest, falloff);
                weightSum += weight;
                red += weight * rgb[index][0];
                green += weight * rgb[index][1];
                blue += weight * rgb[index][2];
            }
            uint8_t *pixel = pixels + y * bytesPerRow + x * 4;
            pixel[0] = (uint8_t)(red / weightSum);
            pixel[1] = (uint8_t)(green / weightSum);
            pixel[2] = (uint8_t)(blue / weightSum);
            pixel[3] = 255;
        }
    }
    
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmapContext = CGBitmapContextCreate(pixels, width, height, 8, bytesPerRow, colorSpace, kCGBitmapByteOrderDefault | kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(colorSpace);
    if (bitmapContext == NULL)
        return;
    CGImageRef blendImage = CGBitmapContextCreateImage(bitmapContext);
    CGContextRelease(bitmapContext);
    CGContextSetInterpolationQuality(UIGraphicsGetCurrentContext(), kCGInterpolationHigh);
    [[UIImage imageWithCGImage:blendImage] drawInRect:CGRectMake(0.0f, 0.0f, size.width, size.height)];
    CGImageRelease(blendImage);
}

@interface TGOwnGradientWallpaperInfo ()
{
    UIImage *_thumbnailImage;
}

@end

@implementation TGOwnGradientWallpaperInfo

- (instancetype)initWithColors:(NSArray *)colors angle:(int32_t)angle blur:(int32_t)blur dimming:(int32_t)dimming
{
    self = [super init];
    if (self != nil)
    {
        _colors = [colors copy];
        _angle = angle;
        _blur = MAX(0, MIN(TGOwnGradientMaximumPercent, blur));
        _dimming = MAX(0, MIN(TGOwnGradientMaximumPercent, dimming));
    }
    return self;
}

- (UIImage *)imageWithSize:(CGSize)size
{
    if (size.width < 1.0f || size.height < 1.0f || _colors.count == 0)
        return nil;
    
    CGRect bounds = CGRectMake(0.0f, 0.0f, size.width, size.height);
    CGFloat angle = (CGFloat)_angle * (CGFloat)M_PI / 180.0f;
    CGFloat softness = (CGFloat)_blur / TGOwnGradientMaximumPercent;
    
    UIGraphicsBeginImageContextWithOptions(size, true, 0.0f);
    if (_colors.count == 1)
    {
        [UIColorRGB([_colors[0] unsignedIntValue]) setFill];
        UIRectFill(bounds);
    }
    else if (_colors.count == 2)
        TGOwnGradientDrawLinear(UIGraphicsGetCurrentContext(), size, _colors, angle, softness);
    else
        TGOwnGradientDrawBlend(size, _colors, angle, softness);
    if (_dimming > 0)
    {
        [[UIColor colorWithWhite:0.0f alpha:(CGFloat)_dimming / TGOwnGradientMaximumPercent] setFill];
        UIRectFillUsingBlendMode(bounds, kCGBlendModeNormal);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (UIImage *)thumbnailImage
{
    if (_thumbnailImage == nil)
        _thumbnailImage = [self imageWithSize:CGSizeMake(120.0f, 200.0f)];
    return _thumbnailImage;
}

- (UIImage *)image
{
    return [self imageWithSize:TGCloudThemeWallpaperSize()];
}

- (BOOL)isEqual:(id)object
{
    if (![object isKindOfClass:[TGOwnGradientWallpaperInfo class]])
        return false;
    TGOwnGradientWallpaperInfo *other = object;
    return _angle == other->_angle && _blur == other->_blur && _dimming == other->_dimming && [_colors isEqualToArray:other->_colors];
}

- (NSUInteger)hash
{
    return [_colors.lastObject unsignedIntegerValue] ^ ((NSUInteger)_angle << 14) ^ ((NSUInteger)_blur << 7) ^ (NSUInteger)_dimming;
}

- (NSDictionary *)infoDictionary
{
    return @{ @"_className": NSStringFromClass([self class]), @"colors": _colors, @"angle": @(_angle), @"blur": @(_blur), @"dimming": @(_dimming) };
}

+ (TGWallpaperInfo *)infoWithDictionary:(NSDictionary *)dict
{
    NSArray *colors = dict[@"colors"];
    if (![colors isKindOfClass:[NSArray class]] || colors.count == 0 || colors.count > TGOwnGradientMaximumColorCount)
        return nil;
    return [[TGOwnGradientWallpaperInfo alloc] initWithColors:colors angle:[dict[@"angle"] intValue] blur:[dict[@"blur"] intValue] dimming:[dict[@"dimming"] intValue]];
}

+ (instancetype)defaultWallpaper
{
    return [[self alloc] initWithColors:@[@(0x7fa381), @(0xdbddbb)] angle:45 blur:TGOwnGradientMaximumPercent dimming:0];
}

+ (NSArray *)recentWallpapers
{
    NSMutableArray *wallpapers = [[NSMutableArray alloc] init];
    for (NSDictionary *dictionary in [[NSUserDefaults standardUserDefaults] arrayForKey:TGOwnGradientRecentKey])
    {
        TGWallpaperInfo *wallpaper = [dictionary isKindOfClass:[NSDictionary class]] ? [self infoWithDictionary:dictionary] : nil;
        if (wallpaper != nil)
            [wallpapers addObject:wallpaper];
    }
    return wallpapers;
}

+ (void)addRecentWallpaper:(TGOwnGradientWallpaperInfo *)wallpaper
{
    NSMutableArray *dictionaries = [[NSMutableArray alloc] initWithObjects:[wallpaper infoDictionary], nil];
    for (TGOwnGradientWallpaperInfo *recentWallpaper in [self recentWallpapers])
    {
        if (dictionaries.count < TGOwnGradientRecentLimit && ![recentWallpaper isEqual:wallpaper])
            [dictionaries addObject:[recentWallpaper infoDictionary]];
    }
    [[NSUserDefaults standardUserDefaults] setObject:dictionaries forKey:TGOwnGradientRecentKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

@end
