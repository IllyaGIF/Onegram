#import "TGQRCodeImage.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramPlatform/OGPlatformQRCode.h"

static const NSInteger TGQRCodeFinderSize = 7;

static void TGQRCodeAddRoundedRect(CGMutablePathRef path, CGRect rect, CGFloat topLeft, CGFloat topRight, CGFloat bottomRight, CGFloat bottomLeft)
{
    CGFloat minX = CGRectGetMinX(rect);
    CGFloat minY = CGRectGetMinY(rect);
    CGFloat maxX = CGRectGetMaxX(rect);
    CGFloat maxY = CGRectGetMaxY(rect);
    CGPathMoveToPoint(path, NULL, minX + topLeft, minY);
    CGPathAddLineToPoint(path, NULL, maxX - topRight, minY);
    if (topRight > 0.0f)
        CGPathAddArcToPoint(path, NULL, maxX, minY, maxX, minY + topRight, topRight);
    CGPathAddLineToPoint(path, NULL, maxX, maxY - bottomRight);
    if (bottomRight > 0.0f)
        CGPathAddArcToPoint(path, NULL, maxX, maxY, maxX - bottomRight, maxY, bottomRight);
    CGPathAddLineToPoint(path, NULL, minX + bottomLeft, maxY);
    if (bottomLeft > 0.0f)
        CGPathAddArcToPoint(path, NULL, minX, maxY, minX, maxY - bottomLeft, bottomLeft);
    CGPathAddLineToPoint(path, NULL, minX, minY + topLeft);
    if (topLeft > 0.0f)
        CGPathAddArcToPoint(path, NULL, minX, minY, minX + topLeft, minY, topLeft);
    CGPathCloseSubpath(path);
}

static void TGQRCodeAddUniformRoundedRect(CGMutablePathRef path, CGRect rect, CGFloat radius)
{
    TGQRCodeAddRoundedRect(path, rect, radius, radius, radius, radius);
}

static bool TGQRCodeIsFinderModule(NSInteger x, NSInteger y, NSInteger size)
{
    bool left = x < TGQRCodeFinderSize;
    bool right = x >= size - TGQRCodeFinderSize;
    bool top = y < TGQRCodeFinderSize;
    bool bottom = y >= size - TGQRCodeFinderSize;
    return (left && top) || (right && top) || (left && bottom);
}

@implementation TGQRCodeImage

+ (UIImage *)applicationIcon
{
    static UIImage *icon = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        NSDictionary *info = [[NSBundle mainBundle] infoDictionary];
        NSMutableArray *names = [[NSMutableArray alloc] init];
        NSArray *primaryFiles = info[@"CFBundleIcons"][@"CFBundlePrimaryIcon"][@"CFBundleIconFiles"];
        if ([primaryFiles isKindOfClass:[NSArray class]])
            [names addObjectsFromArray:primaryFiles];
        NSArray *legacyFiles = info[@"CFBundleIconFiles"];
        if ([legacyFiles isKindOfClass:[NSArray class]])
            [names addObjectsFromArray:legacyFiles];
        CGFloat bestWidth = 0.0f;
        for (NSString *name in names)
        {
            if (![name isKindOfClass:[NSString class]] || name.length == 0)
                continue;
            NSString *baseName = [name.pathExtension isEqualToString:@"png"] ? [name stringByDeletingPathExtension] : name;
            NSString *path = [[NSBundle mainBundle] pathForResource:baseName ofType:@"png"];
            UIImage *image = path == nil ? nil : [[UIImage alloc] initWithContentsOfFile:path];
            if (image == nil)
                continue;
            CGFloat width = image.size.width * image.scale;
            if (width > bestWidth)
            {
                bestWidth = width;
                icon = image;
            }
        }
    });
    return icon;
}

+ (UIImage *)imageWithString:(NSString *)string side:(CGFloat)side foregroundColor:(UIColor *)foregroundColor backgroundColor:(UIColor *)backgroundColor icon:(UIImage *)icon
{
    if (string.length == 0 || side < 1.0f)
        return nil;
    OGPlatformQRCodeMatrix *matrix = OGPlatformQRCodeEncode(string, icon != nil ? OGPlatformQRCodeCorrectionHigh : OGPlatformQRCodeCorrectionMedium);
    if (matrix == nil)
        return nil;
    
    NSInteger size = matrix.size;
    CGFloat quietZone = 1.0f;
    CGFloat module = side / (size + quietZone * 2.0f);
    CGFloat origin = module * quietZone;
    
    NSInteger iconModules = 0;
    if (icon != nil)
    {
        iconModules = (NSInteger)floor(size * 0.24);
        if ((size - iconModules) % 2 != 0)
            iconModules += 1;
    }
    NSInteger iconStart = (size - iconModules) / 2;
    NSInteger iconEnd = iconStart + iconModules;
    
    bool (^isDark)(NSInteger, NSInteger) = ^bool(NSInteger x, NSInteger y)
    {
        if (x < 0 || y < 0 || x >= size || y >= size)
            return false;
        if (TGQRCodeIsFinderModule(x, y, size))
            return false;
        if (iconModules > 0 && x >= iconStart && x < iconEnd && y >= iconStart && y < iconEnd)
            return false;
        return [matrix isDarkAtX:x y:y];
    };
    
    CGMutablePathRef modulesPath = CGPathCreateMutable();
    CGFloat radius = module / 2.0f;
    for (NSInteger y = 0; y < size; y++)
    {
        for (NSInteger x = 0; x < size; x++)
        {
            if (!isDark(x, y))
                continue;
            bool top = isDark(x, y - 1);
            bool bottom = isDark(x, y + 1);
            bool left = isDark(x - 1, y);
            bool right = isDark(x + 1, y);
            CGRect rect = CGRectMake(origin + x * module, origin + y * module, module, module);
            TGQRCodeAddRoundedRect(modulesPath, rect, (!top && !left) ? radius : 0.0f, (!top && !right) ? radius : 0.0f, (!bottom && !right) ? radius : 0.0f, (!bottom && !left) ? radius : 0.0f);
        }
    }
    
    CGMutablePathRef finderPath = CGPathCreateMutable();
    CGPoint finderOrigins[3] = { CGPointMake(0.0f, 0.0f), CGPointMake(size - TGQRCodeFinderSize, 0.0f), CGPointMake(0.0f, size - TGQRCodeFinderSize) };
    for (int index = 0; index < 3; index++)
    {
        CGRect outer = CGRectMake(origin + finderOrigins[index].x * module, origin + finderOrigins[index].y * module, module * TGQRCodeFinderSize, module * TGQRCodeFinderSize);
        CGRect hole = CGRectInset(outer, module, module);
        CGRect inner = CGRectInset(outer, module * 2.0f, module * 2.0f);
        TGQRCodeAddUniformRoundedRect(finderPath, outer, module * 2.4f);
        TGQRCodeAddUniformRoundedRect(finderPath, hole, module * 1.5f);
        TGQRCodeAddUniformRoundedRect(finderPath, inner, module * 1.1f);
    }
    
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), backgroundColor != nil && CGColorGetAlpha(backgroundColor.CGColor) >= 1.0f, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (backgroundColor != nil)
    {
        CGContextSetFillColorWithColor(context, backgroundColor.CGColor);
        CGContextFillRect(context, CGRectMake(0.0f, 0.0f, side, side));
    }
    CGContextSetFillColorWithColor(context, (foregroundColor ?: [UIColor blackColor]).CGColor);
    CGContextAddPath(context, modulesPath);
    CGContextFillPath(context);
    CGContextAddPath(context, finderPath);
    CGContextEOFillPath(context);
    CGPathRelease(modulesPath);
    CGPathRelease(finderPath);
    
    if (icon != nil && iconModules > 0)
    {
        CGFloat inset = module * 0.6f;
        CGRect iconRect = CGRectInset(CGRectMake(origin + iconStart * module, origin + iconStart * module, iconModules * module, iconModules * module), inset, inset);
        CGMutablePathRef iconPath = CGPathCreateMutable();
        TGQRCodeAddUniformRoundedRect(iconPath, iconRect, iconRect.size.width * 0.225f);
        CGContextSaveGState(context);
        CGContextAddPath(context, iconPath);
        CGContextClip(context);
        CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
        [icon drawInRect:iconRect];
        CGContextRestoreGState(context);
        CGPathRelease(iconPath);
    }
    
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@end
