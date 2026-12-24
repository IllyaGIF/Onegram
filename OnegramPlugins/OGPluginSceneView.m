#import "OGPluginSceneView.h"
#import "OGSceneAnimatedSource.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGHacks.h"
#import "OGPluginMusicSpectrum.h"

#if OG_PLUGINS_AVAILABLE

#import "OGPlugins.h"

#import <ImageIO/ImageIO.h>
#import <CoreText/CoreText.h>
#import <QuartzCore/QuartzCore.h>
#import <AVFoundation/AVFoundation.h>
#import <CommonCrypto/CommonDigest.h>
#import <objc/message.h>
#import <dlfcn.h>
#import <math.h>
#import <stdlib.h>
#import <stdint.h>
#import "../Telegraph/TGAnimatedStickerFrames.h"
#import "../Telegraph/OGStickerWorker.h"
#import "../OnegramRuntime/OGCPUProfiler.h"
#import "../OnegramRuntime/OGDeviceTier.h"
#import "../thirdparty/WebP.framework/Headers/decode.h"

static UIColor *OGSceneColor(NSString *string)
{
    if (![string isKindOfClass:[NSString class]] || (string.length != 7 && string.length != 9) || ![string hasPrefix:@"#"])
        return nil;
    unsigned long long components = 0;
    NSScanner *scanner = [NSScanner scannerWithString:[string substringFromIndex:1]];
    if (![scanner scanHexLongLong:&components] || !scanner.isAtEnd)
        return nil;
    CGFloat alpha = string.length == 9 ? (components & 255) / 255.0f : 1.0f;
    if (string.length == 9)
        components >>= 8;
    return [UIColor colorWithRed:((components >> 16) & 255) / 255.0f green:((components >> 8) & 255) / 255.0f blue:(components & 255) / 255.0f alpha:alpha];
}

static CGFloat OGSceneNumber(id value, CGFloat fallback)
{
    if (![value isKindOfClass:[NSNumber class]])
        return fallback;
    double number = [value doubleValue];
    CGFloat result = (CGFloat)number;
    return isfinite(number) && isfinite(result) ? result : fallback;
}

static CGImageRef OGSceneTintedParticleImage(CGImageRef source, UIColor *tint)
{
    if (source == NULL)
        return NULL;
    size_t width = CGImageGetWidth(source);
    size_t height = CGImageGetHeight(source);
    if (width == 0 || height == 0)
        return NULL;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, 0, space,
                                                 kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (context == NULL)
        return NULL;
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), source);
    if (tint != nil)
    {
        CGFloat red = 1, green = 1, blue = 1, alpha = 1;
        [tint getRed:&red green:&green blue:&blue alpha:&alpha];
        unsigned char *pixels = CGBitmapContextGetData(context);
        size_t stride = CGBitmapContextGetBytesPerRow(context);
        for (size_t row = 0; row < height; row++)
            for (size_t column = 0; column < width; column++)
            {
                unsigned char *pixel = pixels + row * stride + column * 4;
                pixel[0] = (unsigned char)(pixel[0] * red * alpha);
                pixel[1] = (unsigned char)(pixel[1] * green * alpha);
                pixel[2] = (unsigned char)(pixel[2] * blue * alpha);
                pixel[3] = (unsigned char)(pixel[3] * alpha);
            }
    }
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    return image;
}

static float OGSceneFrameRandom(uint32_t index, uint32_t salt)
{
    uint32_t value = index * UINT32_C(374761393) + salt * UINT32_C(668265263);
    value = (value ^ (value >> 13)) * UINT32_C(1274126177);
    return (float)((value ^ (value >> 16)) >> 8) / 16777216.0f;
}

static float OGSceneFrameSpread(uint32_t index, uint32_t salt)
{
    return OGSceneFrameRandom(index, salt) * 2.0f - 1.0f;
}

static float OGSceneFrameFraction(float number)
{
    return number - floorf(number);
}

static float OGSceneFrameClamp(float value, float minimum, float maximum)
{
    return MIN(maximum, MAX(minimum, value));
}

static void OGSceneFrameParticle(NSDictionary *parameters, NSUInteger index, float time,
                                 float *x, float *y, float *rotation, float *opacity, float *size)
{
    float speed = OGSceneNumber(parameters[@"speed"], 100);
    float life = 260.0f / MAX(1.0f, speed);
    float chaos = OGSceneFrameClamp(OGSceneNumber(parameters[@"chaos"], 0) / 100.0f, 0, 1);
    float swirl = OGSceneFrameClamp(OGSceneNumber(parameters[@"swirl"], 0) / 100.0f, 0, 1);
    float twinkle = OGSceneFrameClamp(OGSceneNumber(parameters[@"twinkle"], 0) / 100.0f, 0, 1);
    float field = 256.0f + OGSceneNumber(parameters[@"field"], 40) * 2.0f;
    float reach = OGSceneNumber(parameters[@"spread"], 90);
    float age = OGSceneFrameFraction(time / MAX(.05f, (1.0f + .6f * chaos * OGSceneFrameSpread(index, 1)) * life)
                                     + OGSceneFrameFraction(.618034f * index + .5f));
    float originX = 128.0f - field * .5f + OGSceneFrameFraction(.7548777f * index + .5f) * field;
    float originY = 128.0f - field * .5f + OGSceneFrameFraction(.5698403f * index + .5f) * field;
    float offX = originX - 128.0f;
    float offY = originY - 128.0f;
    float distance = hypotf(offX, offY);
    float course = (OGSceneNumber(parameters[@"course"], 0) +
                    OGSceneNumber(parameters[@"scatter"], 0) * OGSceneFrameSpread(index, 2)) * M_PI / 180.0f;
    float dx, dy;
    NSUInteger flow = (NSUInteger)OGSceneNumber(parameters[@"flow"], 0);
    if (flow == 0 || distance <= .0001f)
    {
        dx = sinf(course);
        dy = -cosf(course);
    }
    else
    {
        float direction = flow == 2 ? -1.0f : 1.0f;
        float radialX = offX / distance * direction;
        float radialY = offY / distance * direction;
        dx = radialX * cosf(course) - radialY * sinf(course);
        dy = radialX * sinf(course) + radialY * cosf(course);
    }
    float displacement = (1.0f + .7f * chaos * OGSceneFrameSpread(index, 3)) * reach * age;
    *x = originX + dx * displacement;
    *y = originY + dy * displacement;
    if (swirl > 0)
    {
        float wobble = swirl * reach * .5f * age *
                       sinf(((OGSceneFrameRandom(index, 4) * 2.0f + 1.2f) * age +
                             OGSceneFrameRandom(index, 5)) * (float)(2 * M_PI));
        *x -= dy * wobble;
        *y += dx * wobble;
    }
    *y += OGSceneNumber(parameters[@"gravity"], 0) / 100.0f * reach * 1.2f * age * age;
    *rotation = OGSceneNumber(parameters[@"turn"], 0) +
                OGSceneNumber(parameters[@"twist"], 0) * age *
                (OGSceneFrameRandom(index, 6) < .5f ? -1.0f : 1.0f);
    float fade = OGSceneFrameClamp(MIN(age / .18f, (1.0f - age) / .34f), 0, 1);
    float flicker = 1.0f - twinkle * .75f *
                    (1.0f - (cosf((age * 3.0f + OGSceneFrameRandom(index, 7)) * (float)(2 * M_PI)) * .5f + .5f));
    *opacity = fade * flicker;
    *size = MAX(.05f, (.65f + age * .35f) * (1.0f + chaos * .5f * OGSceneFrameSpread(index, 8)));
}

static CGPoint OGScenePoint(NSArray *numbers)
{
    if (![numbers isKindOfClass:[NSArray class]] || numbers.count != 2)
        return CGPointZero;
    return CGPointMake(OGSceneNumber(numbers[0], 0), OGSceneNumber(numbers[1], 0));
}

static CGRect OGSceneRect(NSArray *numbers)
{
    if (![numbers isKindOfClass:[NSArray class]] || numbers.count != 4)
        return CGRectZero;
    return CGRectMake(OGSceneNumber(numbers[0], 0), OGSceneNumber(numbers[1], 0),
                      OGSceneNumber(numbers[2], 0), OGSceneNumber(numbers[3], 0));
}

static CGPoint OGSceneTransformAnchor(NSDictionary *transform)
{
    NSArray *anchor = transform[@"anchor"];
    return [anchor isKindOfClass:[NSArray class]] && anchor.count == 2 ? OGScenePoint(anchor) : CGPointMake(.5f, .5f);
}

static void OGScenePlaceTransformed(CALayer *host, CALayer *layer, CGRect frame, NSDictionary *transform)
{
    CGPoint anchor = OGSceneTransformAnchor(transform);
    NSArray *scale = transform[@"scale"];
    BOOL scaled = [scale isKindOfClass:[NSArray class]] && scale.count == 2;
    CGFloat sx = scaled ? OGSceneNumber(scale[0], 1) : 1;
    CGFloat sy = scaled ? OGSceneNumber(scale[1], 1) : 1;
    host.transform = CATransform3DIdentity;
    host.anchorPoint = anchor;
    host.bounds = CGRectMake(0, 0, frame.size.width, frame.size.height);
    host.position = CGPointMake(frame.origin.x + frame.size.width * anchor.x, frame.origin.y + frame.size.height * anchor.y);
    layer.anchorPoint = anchor;
    layer.bounds = host.bounds;
    layer.position = CGPointMake(frame.size.width * anchor.x, frame.size.height * anchor.y);
    CATransform3D matrix = CATransform3DMakeScale(sx, sy, 1);
    host.transform = CATransform3DRotate(matrix, OGSceneNumber(transform[@"rotation"], 0) * (CGFloat)M_PI / 180.0f, 0, 0, 1);
}

static CGPoint OGSceneTransformedOrigin(CGRect frame, NSDictionary *transform)
{
    CGPoint anchor = OGSceneTransformAnchor(transform);
    return CGPointMake(-frame.origin.x + frame.size.width * (anchor.x - .5f),
                       -frame.origin.y + frame.size.height * (anchor.y - .5f));
}

static CGPathRef OGScenePath(NSDictionary *source, CGRect bounds)
{
    NSString *shape = source[@"shape"];
    if ([shape isEqualToString:@"ellipse"])
        return CGPathCreateWithEllipseInRect(bounds, NULL);
    if ([shape isEqualToString:@"roundrect"])
    {
        NSArray *corners = source[@"corner_radii"];
        if ([corners isKindOfClass:[NSArray class]] && corners.count == 4)
        {
            CGFloat x = bounds.origin.x, y = bounds.origin.y;
            CGFloat w = bounds.size.width, h = bounds.size.height;
            CGFloat limit = MIN(w, h) / 2.0f;
            CGFloat tl = MIN(limit, MAX(0, OGSceneNumber(corners[0], 0)));
            CGFloat tr = MIN(limit, MAX(0, OGSceneNumber(corners[1], 0)));
            CGFloat br = MIN(limit, MAX(0, OGSceneNumber(corners[2], 0)));
            CGFloat bl = MIN(limit, MAX(0, OGSceneNumber(corners[3], 0)));
            CGMutablePathRef path = CGPathCreateMutable();
            CGPathMoveToPoint(path, NULL, x + tl, y);
            CGPathAddLineToPoint(path, NULL, x + w - tr, y);
            CGPathAddArcToPoint(path, NULL, x + w, y, x + w, y + tr, tr);
            CGPathAddLineToPoint(path, NULL, x + w, y + h - br);
            CGPathAddArcToPoint(path, NULL, x + w, y + h, x + w - br, y + h, br);
            CGPathAddLineToPoint(path, NULL, x + bl, y + h);
            CGPathAddArcToPoint(path, NULL, x, y + h, x, y + h - bl, bl);
            CGPathAddLineToPoint(path, NULL, x, y + tl);
            CGPathAddArcToPoint(path, NULL, x, y, x + tl, y, tl);
            CGPathCloseSubpath(path);
            return path;
        }
        CGFloat radius = MIN(MIN(bounds.size.width, bounds.size.height) / 2.0f, OGSceneNumber(source[@"corner_radius"], 0));
        UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:radius];
        return CGPathCreateCopy(path.CGPath);
    }
    if ([shape isEqualToString:@"polygon"] && [source[@"points"] isKindOfClass:[NSArray class]])
    {
        NSArray *points = source[@"points"];
        CGMutablePathRef path = CGPathCreateMutable();
        for (NSUInteger i = 0; i < points.count; i++)
        {
            CGPoint position = OGScenePoint(points[i]);
            CGFloat x = position.x * bounds.size.width;
            CGFloat y = position.y * bounds.size.height;
            if (i == 0)
                CGPathMoveToPoint(path, NULL, x, y);
            else
                CGPathAddLineToPoint(path, NULL, x, y);
        }
        if (![source[@"closed"] isEqual:@NO])
            CGPathCloseSubpath(path);
        return path;
    }
    return CGPathCreateWithRect(bounds, NULL);
}

static void OGSceneApplyGradientStroke(CALayer *layer, NSDictionary *node)
{
    NSArray *colors = node[@"stroke_colors"];
    CAGradientLayer *existing = nil;
    for (CALayer *child in layer.sublayers)
        if ([child.name isEqualToString:@"og.scene.gradient-stroke"] && [child isKindOfClass:[CAGradientLayer class]])
            existing = (CAGradientLayer *)child;
    if (![colors isKindOfClass:[NSArray class]] || colors.count < 2 || OGSceneNumber(node[@"stroke_width"], 0) <= 0)
    {
        [existing removeFromSuperlayer];
        return;
    }
    CAGradientLayer *gradient = existing ?: [CAGradientLayer layer];
    gradient.name = @"og.scene.gradient-stroke";
    gradient.frame = CGRectMake(0, 0, layer.bounds.size.width, layer.bounds.size.height);
    NSMutableArray *stops = [NSMutableArray arrayWithCapacity:colors.count];
    for (NSString *entry in colors)
    {
        UIColor *__attribute__((objc_precise_lifetime)) tint = OGSceneColor(entry);
        [stops addObject:(id)tint.CGColor];
    }
    gradient.colors = stops;
    gradient.startPoint = OGScenePoint(node[@"stroke_start"]);
    gradient.endPoint = OGScenePoint(node[@"stroke_end"]);
    CAShapeLayer *mask = [CAShapeLayer layer];
    mask.frame = gradient.bounds;
    CGPathRef path = OGScenePath(node, gradient.bounds);
    mask.path = path;
    CGPathRelease(path);
    mask.fillColor = [UIColor clearColor].CGColor;
    mask.strokeColor = [UIColor whiteColor].CGColor;
    mask.lineWidth = OGSceneNumber(node[@"stroke_width"], 0);
    gradient.mask = mask;
    if (existing == nil)
        [layer addSublayer:gradient];
}

static NSString *OGSceneLocalFile(NSString *path)
{
    if (![path isKindOfClass:[NSString class]] || ![path isAbsolutePath])
        return nil;
    NSString *resolved = OGPythonAuditReadablePath(path);
    if (resolved == nil)
        return nil;
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:resolved error:NULL];
    if (attributes == nil || [attributes fileSize] > 12 * 1024 * 1024)
        return nil;
    return resolved;
}

static NSString *OGSceneLocalVideo(NSString *path)
{
    if (![path isKindOfClass:[NSString class]] || ![path isAbsolutePath])
        return nil;
    NSString *resolved = OGPythonAuditReadablePath(path);
    if (resolved == nil)
        return nil;
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:resolved error:NULL];
    if (attributes == nil || [attributes fileSize] > 96 * 1024 * 1024 || [attributes fileSize] == 0)
        return nil;
    return resolved;
}

static CGFontRef OGSceneFont(NSString *path)
{
    NSString *validated = OGSceneLocalFile(path);
    if (validated == nil || ![@[@"ttf", @"otf"] containsObject:[[validated pathExtension] lowercaseString]])
        return NULL;
    static NSMutableDictionary *fonts;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ fonts = [[NSMutableDictionary alloc] init]; });
    @synchronized (fonts)
    {
        id cached = fonts[validated];
        if (cached != nil)
            return (__bridge CGFontRef)cached;
        CGDataProviderRef provider = CGDataProviderCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:validated]);
        if (provider == NULL)
            return NULL;
        CGFontRef font = CGFontCreateWithDataProvider(provider);
        CGDataProviderRelease(provider);
        if (font == NULL)
            return NULL;
        static void *coreText;
        static dispatch_once_t coreTextOnce;
        dispatch_once(&coreTextOnce, ^{ coreText = dlopen("/System/Library/Frameworks/CoreText.framework/CoreText", RTLD_LAZY | RTLD_LOCAL); });
        void *registration = dlsym(coreText != NULL ? coreText : RTLD_DEFAULT, "CTFontManagerRegisterGraphicsFont");
        if (registration != NULL)
        {
            Boolean (*registerFont)(CGFontRef, CFErrorRef *) = registration;
            CFErrorRef error = NULL;
            registerFont(font, &error);
            if (error != NULL)
                CFRelease(error);
        }
        fonts[validated] = (__bridge id)font;
        CGFontRelease(font);
        return (__bridge CGFontRef)fonts[validated];
    }
}

static void OGSceneApplyTextStyle(CATextLayer *text, NSDictionary *node)
{
    CGFontRef font = OGSceneFont(node[@"font"]);
    if (font != NULL)
        text.font = font;
    else if (OGSceneNumber(node[@"weight"], 400) >= 600)
        text.font = (__bridge CFTypeRef)[UIFont boldSystemFontOfSize:12.0f].fontName;
    if ([node[@"truncate"] boolValue])
        text.truncationMode = kCATruncationEnd;
    text.wrapped = [node[@"wrap"] boolValue];
}

static CTFontRef OGSceneTextFont(NSDictionary *node, CGFloat size)
{
    BOOL bold = OGSceneNumber(node[@"weight"], 400) >= 600;
    CGAffineTransform slant = [node[@"italic"] boolValue] ? CGAffineTransformMake(1, 0, .2f, 1, 0, 0) : CGAffineTransformIdentity;
    CGFontRef custom = OGSceneFont(node[@"font"]);
    if (custom != NULL)
        return CTFontCreateWithGraphicsFont(custom, size, &slant, NULL);
    NSString *family = node[@"family"];
    if ([family isEqualToString:@"monospace"] || [family isEqualToString:@"serif"])
    {
        NSString *name = [family isEqualToString:@"monospace"] ? (bold ? @"Courier-Bold" : @"Courier") :
                         (bold ? @"TimesNewRomanPS-BoldMT" : @"TimesNewRomanPSMT");
        return CTFontCreateWithName((__bridge CFStringRef)name, size, &slant);
    }
    CTFontRef system = CTFontCreateUIFontForLanguage(bold ? kCTFontEmphasizedSystemFontType : kCTFontSystemFontType, size, NULL);
    if (system == NULL || CGAffineTransformIsIdentity(slant))
        return system;
    CTFontRef slanted = CTFontCreateCopyWithAttributes(system, size, &slant, NULL);
    CFRelease(system);
    return slanted;
}

static NSAttributedString *OGSceneTextAttributed(NSDictionary *node, CGFloat size, CGFloat scale, CGColorRef color)
{
    NSString *string = [node[@"text"] isKindOfClass:[NSString class]] ? node[@"text"] : @"";
    CTFontRef font = OGSceneTextFont(node, size);
    if (font == NULL)
        return nil;
    NSMutableDictionary *attributes = [@{ (__bridge id)kCTFontAttributeName: (__bridge id)font } mutableCopy];
    CFRelease(font);
    if (color != NULL)
        attributes[(__bridge id)kCTForegroundColorAttributeName] = (__bridge id)color;
    if (node[@"letter_spacing"] != nil)
        attributes[(__bridge id)kCTKernAttributeName] = @(OGSceneNumber(node[@"letter_spacing"], 0) * scale);
    if ([node[@"underline"] boolValue])
        attributes[(__bridge id)kCTUnderlineStyleAttributeName] = @(kCTUnderlineStyleSingle);
    NSString *align = node[@"align"];
    CTTextAlignment alignment = [align isEqualToString:@"center"] ? kCTCenterTextAlignment :
                                [align isEqualToString:@"right"] ? kCTRightTextAlignment : kCTLeftTextAlignment;
    CGFloat lineHeight = OGSceneNumber(node[@"line_height"], 0) * scale;
    CTParagraphStyleSetting settings[] = {
        { kCTParagraphStyleSpecifierAlignment, sizeof(alignment), &alignment },
        { kCTParagraphStyleSpecifierMinimumLineHeight, sizeof(lineHeight), &lineHeight },
        { kCTParagraphStyleSpecifierMaximumLineHeight, sizeof(lineHeight), &lineHeight },
    };
    CTParagraphStyleRef paragraph = CTParagraphStyleCreate(settings, lineHeight > 0 ? 3 : 1);
    if (paragraph != NULL)
    {
        attributes[(__bridge id)kCTParagraphStyleAttributeName] = (__bridge id)paragraph;
        CFRelease(paragraph);
    }
    return [[NSAttributedString alloc] initWithString:string attributes:attributes];
}

static CGFloat OGSceneTextWidth(NSAttributedString *attributed)
{
    if (attributed.length == 0)
        return 0;
    CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)attributed);
    if (line == NULL)
        return 0;
    CGFloat width = (CGFloat)CTLineGetTypographicBounds(line, NULL, NULL, NULL);
    CFRelease(line);
    return width;
}

static void OGSceneApplyTextContent(CATextLayer *text, NSDictionary *node, CGFloat scale)
{
    for (CALayer *sublayer in [text.sublayers copy])
        if ([sublayer.name isEqualToString:@"og.strikethrough"])
            [sublayer removeFromSuperlayer];
    NSString *string = [node[@"text"] isKindOfClass:[NSString class]] ? node[@"text"] : @"";
    BOOL strike = [node[@"strikethrough"] boolValue];
    if (node[@"letter_spacing"] == nil && node[@"line_height"] == nil && node[@"family"] == nil &&
        ![node[@"italic"] boolValue] && ![node[@"underline"] boolValue] && !strike)
    {
        text.string = string;
        return;
    }
    UIColor *__attribute__((objc_precise_lifetime)) color = OGSceneColor(node[@"color"]) ?: [UIColor whiteColor];
    NSAttributedString *attributed = OGSceneTextAttributed(node, text.fontSize, scale, color.CGColor);
    if (attributed == nil)
    {
        text.string = string;
        return;
    }
    text.string = attributed;
    if (!strike)
        return;
    CTFontRef font = OGSceneTextFont(node, text.fontSize);
    if (font == NULL)
        return;
    CGFloat ascent = CTFontGetAscent(font);
    CGFloat middle = CTFontGetXHeight(font) / 2;
    CFRelease(font);
    CGFloat width = MIN(text.bounds.size.width, OGSceneTextWidth(attributed));
    NSString *align = node[@"align"];
    CGFloat left = [align isEqualToString:@"center"] ? (text.bounds.size.width - width) / 2 :
                   [align isEqualToString:@"right"] ? text.bounds.size.width - width : 0;
    CGFloat thickness = MAX(1, text.fontSize / 16);
    CALayer *line = [CALayer layer];
    line.name = @"og.strikethrough";
    line.backgroundColor = color.CGColor;
    line.frame = CGRectMake(left, ascent - middle - thickness / 2, width, thickness);
    [text addSublayer:line];
}

static CGImageRef OGSceneWebPImage(NSString *path, NSUInteger side)
{
    if (![[[path pathExtension] lowercaseString] isEqualToString:@"webp"])
        return NULL;
    NSData *data = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:NULL];
    if (data.length < 16 || data.length > 12 * 1024 * 1024)
        return NULL;
    int width = 0;
    int height = 0;
    if (!WebPGetInfo(data.bytes, data.length, &width, &height) || width <= 0 || height <= 0 || width > 8192 || height > 8192)
        return NULL;
    NSUInteger limit = MAX(1, MIN(512, side));
    CGFloat ratio = MIN(1.0f, (CGFloat)limit / MAX(width, height));
    size_t scaledWidth = MAX(1, (size_t)ceilf(width * ratio));
    size_t scaledHeight = MAX(1, (size_t)ceilf(height * ratio));
    NSMutableData *pixels = [[NSMutableData alloc] initWithLength:scaledWidth * scaledHeight * 4];
    WebPDecoderConfig decoder;
    if (!WebPInitDecoderConfig(&decoder))
        return NULL;
    decoder.options.use_scaling = 1;
    decoder.options.scaled_width = (int)scaledWidth;
    decoder.options.scaled_height = (int)scaledHeight;
    decoder.output.colorspace = MODE_RGBA;
    decoder.output.is_external_memory = 1;
    decoder.output.u.RGBA.rgba = pixels.mutableBytes;
    decoder.output.u.RGBA.stride = (int)(scaledWidth * 4);
    decoder.output.u.RGBA.size = pixels.length;
    VP8StatusCode decoded = WebPDecode(data.bytes, data.length, &decoder);
    WebPFreeDecBuffer(&decoder.output);
    if (decoded != VP8_STATUS_OK)
        return NULL;
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)pixels);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGImageRef image = CGImageCreate(scaledWidth, scaledHeight, 8, 32, scaledWidth * 4, space,
                                     kCGImageAlphaLast | kCGBitmapByteOrder32Big, provider, NULL, false,
                                     kCGRenderingIntentDefault);
    CGColorSpaceRelease(space);
    CGDataProviderRelease(provider);
    return image;
}

static CGImageRef OGSceneImage(NSString *path, NSUInteger side)
{
    NSURL *url = [NSURL fileURLWithPath:path];
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (source == NULL)
        return OGSceneWebPImage(path, side);
    NSDictionary *options = @{ (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                               (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
                               (id)kCGImageSourceThumbnailMaxPixelSize: @(MAX(1, MIN(512, side))),
                               (id)kCGImageSourceShouldCache: @YES };
    CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    return image != NULL ? image : OGSceneWebPImage(path, side);
}

@interface OGSceneCacheEntry : NSObject
@property (nonatomic, strong) id value;
@property (nonatomic, strong) id key;
@property (nonatomic) NSUInteger cost;
@property (nonatomic) NSUInteger sequence;
@end

@implementation OGSceneCacheEntry
@end

@interface OGSceneBudgetCache : NSCache
- (uint64_t)memoryBytes;
- (void)trimToFraction:(double)fraction;
@end

@implementation OGSceneBudgetCache
{
    NSHashTable *_tracked;
    NSUInteger _sequence;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        _tracked = TGWeakObjectHashTable();
    return self;
}

- (id)objectForKey:(id)key
{
    return ((OGSceneCacheEntry *)[super objectForKey:key]).value;
}

- (void)setObject:(id)object forKey:(id)key cost:(NSUInteger)cost
{
    if (object == nil || key == nil)
        return;
    OGSceneCacheEntry *entry = [[OGSceneCacheEntry alloc] init];
    entry.key = key;
    entry.value = object;
    entry.cost = cost;
    @synchronized (_tracked)
    {
        entry.sequence = ++_sequence;
        [_tracked addObject:entry];
    }
    [super setObject:entry forKey:key cost:cost];
}

- (uint64_t)memoryBytes
{
    uint64_t total = 0;
    @synchronized (_tracked)
    {
        for (OGSceneCacheEntry *entry in [_tracked allObjects])
            total += entry.cost;
    }
    return total;
}

- (void)trimToFraction:(double)fraction
{
    NSArray *entries;
    @synchronized (_tracked)
    {
        entries = [[_tracked allObjects] sortedArrayUsingComparator:^NSComparisonResult(OGSceneCacheEntry *left, OGSceneCacheEntry *right)
        {
            return left.sequence < right.sequence ? NSOrderedAscending : left.sequence > right.sequence ? NSOrderedDescending : NSOrderedSame;
        }];
    }
    uint64_t remaining = 0;
    for (OGSceneCacheEntry *entry in entries)
        remaining += entry.cost;
    uint64_t target = (uint64_t)((double)remaining * fraction);
    for (OGSceneCacheEntry *entry in entries)
    {
        if (remaining <= target)
            break;
        if ([super objectForKey:entry.key] == entry)
        {
            [super removeObjectForKey:entry.key];
            remaining -= entry.cost;
        }
    }
}

@end

static OGSceneBudgetCache *OGSceneBitmapCache(void);
static OGSceneBudgetCache *OGSceneDescriptionCache(void);

@interface OGSceneMemoryObserver : NSObject
- (void)memoryWarning:(NSNotification *)notification;
- (void)applicationBackground:(NSNotification *)notification;
@end

@implementation OGSceneMemoryObserver

- (void)memoryWarning:(NSNotification *)notification
{
    [OGSceneBitmapCache() removeAllObjects];
    [OGSceneDescriptionCache() removeAllObjects];
}

- (void)applicationBackground:(NSNotification *)notification
{
    [OGSceneBitmapCache() trimToFraction:0.5];
    [OGSceneDescriptionCache() trimToFraction:0.5];
}

@end

static void OGSceneRegisterMemoryPressure(void)
{
    static dispatch_once_t once;
    dispatch_once(&once, ^
    {
        OGCPUProfilerRegisterMemoryCounter(@"scenes", ^uint64_t
        {
            return [OGSceneBitmapCache() memoryBytes] + [OGSceneDescriptionCache() memoryBytes];
        });
        static OGSceneMemoryObserver *observer;
        observer = [[OGSceneMemoryObserver alloc] init];
        [[NSNotificationCenter defaultCenter] addObserver:observer selector:@selector(memoryWarning:)
                                                     name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:observer selector:@selector(applicationBackground:)
                                                     name:UIApplicationDidEnterBackgroundNotification object:nil];
    });
}

static OGSceneBudgetCache *OGSceneBitmapCache(void)
{
    static OGSceneBudgetCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^
    {
        cache = [[OGSceneBudgetCache alloc] init];
        OGDeviceTier tier = OGDeviceTierCurrent();
        cache.totalCostLimit = tier == OGDeviceTierLow ? 6 * 1024 * 1024 :
                               tier == OGDeviceTierMedium ? 12 * 1024 * 1024 : 24 * 1024 * 1024;
    });
    OGSceneRegisterMemoryPressure();
    return cache;
}

static NSDictionary *OGSceneRasterContents(NSDictionary *node)
{
    if ([node[@"kind"] isEqualToString:@"composite"])
        return node;
    NSMutableDictionary *contents = [node mutableCopy];
    for (NSString *key in @[ @"frame", @"opacity", @"blend", @"mask", @"animations" ])
        [contents removeObjectForKey:key];
    return contents;
}

static OGSceneBudgetCache *OGSceneDescriptionCache(void)
{
    static OGSceneBudgetCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^
    {
        cache = [[OGSceneBudgetCache alloc] init];
        OGDeviceTier tier = OGDeviceTierCurrent();
        cache.totalCostLimit = tier == OGDeviceTierLow ? 3 * 1024 * 1024 :
                               tier == OGDeviceTierMedium ? 6 * 1024 * 1024 : 12 * 1024 * 1024;
    });
    OGSceneRegisterMemoryPressure();
    return cache;
}

static NSDictionary *OGSceneCachedDescription(NSDictionary *description)
{
    NSString *digest = description[@"digest"];
    if (![digest isKindOfClass:[NSString class]] || digest.length != CC_SHA256_DIGEST_LENGTH * 2)
    {
        NSData *data = [NSJSONSerialization dataWithJSONObject:description options:0 error:NULL];
        if (data == nil)
            return description;
        unsigned char bytes[CC_SHA256_DIGEST_LENGTH];
        CC_SHA256(data.bytes, (CC_LONG)data.length, bytes);
        NSMutableString *hash = [[NSMutableString alloc] initWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
        for (NSUInteger index = 0; index < CC_SHA256_DIGEST_LENGTH; index++)
            [hash appendFormat:@"%02x", bytes[index]];
        digest = hash;
    }
    NSDictionary *cached = [OGSceneDescriptionCache() objectForKey:digest];
    if (cached != nil)
        return cached;
    NSMutableDictionary *parsed = [description mutableCopy];
    [parsed removeObjectForKey:@"digest"];
    NSDictionary *result = [parsed copy];
    NSData *data = [NSJSONSerialization dataWithJSONObject:result options:0 error:NULL];
    [OGSceneDescriptionCache() setObject:result forKey:digest cost:data.length];
    return result;
}

static NSString *OGSceneAnimationKey(NSString *path)
{
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL];
    NSString *source = [NSString stringWithFormat:@"%@:%@:%@", path, attributes[NSFileSize], attributes[NSFileModificationDate]];
    NSData *data = [source dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char bytes[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, bytes);
    NSMutableString *key = [[NSMutableString alloc] initWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (NSUInteger index = 0; index < CC_SHA256_DIGEST_LENGTH; index++)
        [key appendFormat:@"%02x", bytes[index]];
    return key;
}

static UIImage *OGSceneParticleSprite(void)
{
    static UIImage *sprite;
    static dispatch_once_t once;
    dispatch_once(&once, ^
    {
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(8, 8), NO, 1);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
        CGContextFillEllipseInRect(context, CGRectMake(0, 0, 8, 8));
        sprite = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return sprite;
}

static UIImage *OGSceneGradientBitmap(NSDictionary *description, CGSize dimensions)
{
    NSUInteger width = MAX(1, MIN((NSUInteger)TGAnimatedStickerCurrentTier().maximumPixelSide, (NSUInteger)ceilf(dimensions.width)));
    NSUInteger height = MAX(1, MIN((NSUInteger)TGAnimatedStickerCurrentTier().maximumPixelSide, (NSUInteger)ceilf(dimensions.height)));
    NSString *key = [NSString stringWithFormat:@"%@:%lu:%lu", description, (unsigned long)width, (unsigned long)height];
    UIImage *cached = [OGSceneBitmapCache() objectForKey:key];
    if (cached != nil)
        return cached;
    NSMutableArray *colors = [[NSMutableArray alloc] init];
    for (NSString *value in description[@"colors"])
    {
        UIColor *color = OGSceneColor(value);
        if (color != nil)
            [colors addObject:(id)color.CGColor];
    }
    if (colors.count < 2)
        return nil;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width * 4, space,
                                                 kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    if (context == NULL)
    {
        CGColorSpaceRelease(space);
        return nil;
    }
    NSArray *locations = description[@"locations"];
    CGFloat *stops = NULL;
    if ([locations isKindOfClass:[NSArray class]] && locations.count == colors.count)
    {
        stops = (CGFloat *)calloc(locations.count, sizeof(CGFloat));
        for (NSUInteger i = 0; i < locations.count; i++)
            stops[i] = OGSceneNumber(locations[i], 0);
    }
    if ([description[@"mode"] isEqualToString:@"conic"])
    {
        CGPoint center = OGScenePoint(description[@"center"]);
        center.x *= width;
        center.y *= height;
        NSUInteger count = colors.count;
        CGFloat positions[8];
        CGFloat components[8][4];
        for (NSUInteger index = 0; index < count; index++)
        {
            positions[index] = stops == NULL ? (CGFloat)index / (count - 1) : stops[index];
            [[UIColor colorWithCGColor:(__bridge CGColorRef)colors[index]]
                getRed:&components[index][0] green:&components[index][1]
                blue:&components[index][2] alpha:&components[index][3]];
        }
        uint8_t *pixels = CGBitmapContextGetData(context);
        CGFloat angle = OGSceneNumber(description[@"angle"], 0) * M_PI / 180.0f;
        if (pixels != NULL)
        {
            for (NSUInteger y = 0; y < height; y++)
            {
                uint8_t *row = pixels + y * CGBitmapContextGetBytesPerRow(context);
                for (NSUInteger x = 0; x < width; x++)
                {
                    CGFloat position = atan2((CGFloat)x + .5f - center.x, center.y - (CGFloat)y - .5f) - angle;
                    CGFloat progress = fmod(position / (2 * M_PI) + 1, 1);
                    NSUInteger upper = 1;
                    while (upper + 1 < count && positions[upper] < progress)
                        upper++;
                    CGFloat fraction = MIN(1, MAX(0, (progress - positions[upper - 1]) /
                                              MAX(.00001f, positions[upper] - positions[upper - 1])));
                    CGFloat opacity = components[upper - 1][3] * (1 - fraction) + components[upper][3] * fraction;
                    for (NSUInteger channel = 0; channel < 3; channel++)
                    {
                        CGFloat component = components[upper - 1][channel] * (1 - fraction) +
                                            components[upper][channel] * fraction;
                        row[x * 4 + channel] = (uint8_t)lrintf(component * opacity * 255);
                    }
                    row[x * 4 + 3] = (uint8_t)lrintf(opacity * 255);
                }
            }
        }
    }
    else
    {
        CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, stops);
        if (gradient != NULL)
        {
            if ([description[@"mode"] isEqualToString:@"linear"])
            {
                CGPoint start = OGScenePoint(description[@"start"]);
                CGPoint end = OGScenePoint(description[@"end"]);
                CGContextDrawLinearGradient(context, gradient,
                                            CGPointMake(start.x * width, start.y * height),
                                            CGPointMake(end.x * width, end.y * height),
                                            kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
            }
            else
            {
                CGPoint center = OGScenePoint(description[@"center"]);
                center.x *= width;
                center.y *= height;
                CGFloat radius = OGSceneNumber(description[@"radius"], .75f) * hypotf(width, height);
                CGContextDrawRadialGradient(context, gradient, center, 0, center, radius,
                                            kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
            }
            CGGradientRelease(gradient);
        }
    }
    free(stops);
    CGColorSpaceRelease(space);
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    if (image == NULL)
        return nil;
    UIImage *result = [UIImage imageWithCGImage:image];
    CGImageRelease(image);
    [OGSceneBitmapCache() setObject:result forKey:key cost:width * height * 4];
    return result;
}

static CGImageRef OGSceneMeshImage(NSString *path, NSDictionary *description, CGSize dimensions, NSUInteger maximumSide)
{
    CGImageRef source = OGSceneImage(path, maximumSide);
    if (source == NULL)
        return NULL;
    CGFloat scale = MIN(1.0f, maximumSide / MAX(dimensions.width, dimensions.height));
    size_t width = MAX(1, (size_t)ceilf(dimensions.width * scale));
    size_t height = MAX(1, (size_t)ceilf(dimensions.height * scale));
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width * 4, space,
                                                  kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(space);
    if (context == NULL)
    {
        CGImageRelease(source);
        return NULL;
    }
    CGContextScaleCTM(context, 1, -1);
    CGContextTranslateCTM(context, 0, -(CGFloat)height);
    NSArray *vertices = description[@"vertices"];
    NSArray *uvs = description[@"uvs"];
    NSArray *triangles = description[@"triangles"];
    CGFloat sw = CGImageGetWidth(source);
    CGFloat sh = CGImageGetHeight(source);
    for (NSArray *triangle in triangles)
    {
        if (![triangle isKindOfClass:[NSArray class]] || triangle.count != 3)
            continue;
        NSUInteger a = [triangle[0] unsignedIntegerValue];
        NSUInteger b = [triangle[1] unsignedIntegerValue];
        NSUInteger c = [triangle[2] unsignedIntegerValue];
        if (a >= vertices.count || b >= vertices.count || c >= vertices.count)
            continue;
        CGPoint p0 = OGScenePoint(vertices[a]);
        CGPoint p1 = OGScenePoint(vertices[b]);
        CGPoint p2 = OGScenePoint(vertices[c]);
        CGPoint q0 = OGScenePoint(uvs[a]);
        CGPoint q1 = OGScenePoint(uvs[b]);
        CGPoint q2 = OGScenePoint(uvs[c]);
        p0 = CGPointMake(p0.x * width, p0.y * height);
        p1 = CGPointMake(p1.x * width, p1.y * height);
        p2 = CGPointMake(p2.x * width, p2.y * height);
        q0 = CGPointMake(q0.x * sw, q0.y * sh);
        q1 = CGPointMake(q1.x * sw, q1.y * sh);
        q2 = CGPointMake(q2.x * sw, q2.y * sh);
        CGFloat ux = q1.x - q0.x;
        CGFloat uy = q1.y - q0.y;
        CGFloat vx = q2.x - q0.x;
        CGFloat vy = q2.y - q0.y;
        CGFloat determinant = ux * vy - vx * uy;
        CGFloat area = (p1.x - p0.x) * (p2.y - p0.y) - (p2.x - p0.x) * (p1.y - p0.y);
        if (fabs(determinant) < 0.00001 || fabs(area) < 0.00001)
            continue;
        CGFloat aa = ((p1.x - p0.x) * vy - (p2.x - p0.x) * uy) / determinant;
        CGFloat bb = ((p1.y - p0.y) * vy - (p2.y - p0.y) * uy) / determinant;
        CGFloat cc = (ux * (p2.x - p0.x) - vx * (p1.x - p0.x)) / determinant;
        CGFloat dd = (ux * (p2.y - p0.y) - vx * (p1.y - p0.y)) / determinant;
        CGAffineTransform transform = CGAffineTransformMake(aa, bb, cc, dd,
                                                              p0.x - aa * q0.x - cc * q0.y,
                                                              p0.y - bb * q0.x - dd * q0.y);
        CGContextSaveGState(context);
        CGContextMoveToPoint(context, p0.x, p0.y);
        CGContextAddLineToPoint(context, p1.x, p1.y);
        CGContextAddLineToPoint(context, p2.x, p2.y);
        CGContextClosePath(context);
        CGContextClip(context);
        CGContextConcatCTM(context, transform);
        CGContextDrawImage(context, CGRectMake(0, 0, sw, sh), source);
        CGContextRestoreGState(context);
    }
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    CGImageRelease(source);
    return image;
}

static id OGSceneFilterContext(void)
{
    static id context;
    static dispatch_once_t once;
    dispatch_once(&once, ^
    {
        dlopen("/System/Library/Frameworks/CoreImage.framework/CoreImage", RTLD_LAZY | RTLD_LOCAL);
        Class contextClass = NSClassFromString(@"CIContext");
        if (contextClass != Nil)
            context = ((id (*)(id, SEL, id))objc_msgSend)(contextClass, @selector(contextWithOptions:),
                                                         @{ @"kCIContextUseSoftwareRenderer": @YES });
    });
    return context;
}

static id OGSceneCIVector(CGFloat x, CGFloat y, CGFloat z, CGFloat w)
{
    Class vectorClass = NSClassFromString(@"CIVector");
    if (vectorClass == Nil)
        return nil;
    return ((id (*)(id, SEL, CGFloat, CGFloat, CGFloat, CGFloat))objc_msgSend)(
        vectorClass, @selector(vectorWithX:Y:Z:W:), x, y, z, w);
}

static UIImage *OGSceneFilteredBitmap(UIImage *image, NSArray *filters)
{
    if (image == nil || filters.count == 0)
        return image;
    id context = OGSceneFilterContext();
    Class imageClass = NSClassFromString(@"CIImage");
    Class filterClass = NSClassFromString(@"CIFilter");
    if (context == nil || imageClass == Nil || filterClass == Nil)
        return nil;
    id source = ((id (*)(id, SEL, CGImageRef))objc_msgSend)(imageClass, @selector(imageWithCGImage:), image.CGImage);
    CGRect extent = CGRectMake(0, 0, CGImageGetWidth(image.CGImage), CGImageGetHeight(image.CGImage));
    for (NSDictionary *entry in filters)
    {
        NSString *name = entry[@"type"];
        CGFloat amount = OGSceneNumber(entry[@"amount"], 0);
        id filter = nil;
        if ([name isEqualToString:@"brightness"] || [name isEqualToString:@"invert"] || [name isEqualToString:@"opacity"])
        {
            filter = ((id (*)(id, SEL, id))objc_msgSend)(filterClass, @selector(filterWithName:), @"CIColorMatrix");
            CGFloat multiplier = [name isEqualToString:@"brightness"] ? amount :
                                 [name isEqualToString:@"invert"] ? 1 - 2 * amount : 1;
            CGFloat bias = [name isEqualToString:@"invert"] ? amount : 0;
            [filter setValue:OGSceneCIVector(multiplier, 0, 0, 0) forKey:@"inputRVector"];
            [filter setValue:OGSceneCIVector(0, multiplier, 0, 0) forKey:@"inputGVector"];
            [filter setValue:OGSceneCIVector(0, 0, multiplier, 0) forKey:@"inputBVector"];
            [filter setValue:OGSceneCIVector(0, 0, 0, [name isEqualToString:@"opacity"] ? amount : 1)
                        forKey:@"inputAVector"];
            [filter setValue:OGSceneCIVector(bias, bias, bias, 0) forKey:@"inputBiasVector"];
        }
        else if ([name isEqualToString:@"contrast"] || [name isEqualToString:@"saturate"] || [name isEqualToString:@"grayscale"])
        {
            filter = ((id (*)(id, SEL, id))objc_msgSend)(filterClass, @selector(filterWithName:), @"CIColorControls");
            [filter setValue:@([name isEqualToString:@"contrast"] ? amount : 1) forKey:@"inputContrast"];
            [filter setValue:@([name isEqualToString:@"saturate"] ? amount :
                                [name isEqualToString:@"grayscale"] ? 1 - amount : 1) forKey:@"inputSaturation"];
        }
        else if ([name isEqualToString:@"sepia"])
        {
            CGFloat keep = 1 - amount;
            filter = ((id (*)(id, SEL, id))objc_msgSend)(filterClass, @selector(filterWithName:), @"CIColorMatrix");
            [filter setValue:OGSceneCIVector(keep + .393f * amount, .769f * amount, .189f * amount, 0) forKey:@"inputRVector"];
            [filter setValue:OGSceneCIVector(.349f * amount, keep + .686f * amount, .168f * amount, 0) forKey:@"inputGVector"];
            [filter setValue:OGSceneCIVector(.272f * amount, .534f * amount, keep + .131f * amount, 0) forKey:@"inputBVector"];
            [filter setValue:OGSceneCIVector(0, 0, 0, 1) forKey:@"inputAVector"];
            [filter setValue:OGSceneCIVector(0, 0, 0, 0) forKey:@"inputBiasVector"];
        }
        else if ([name isEqualToString:@"tint"])
        {
            CGFloat red = 0, green = 0, blue = 0, alpha = 1;
            [OGSceneColor(entry[@"color"]) getRed:&red green:&green blue:&blue alpha:&alpha];
            filter = ((id (*)(id, SEL, id))objc_msgSend)(filterClass, @selector(filterWithName:), @"CIColorMatrix");
            [filter setValue:OGSceneCIVector(0, 0, 0, 0) forKey:@"inputRVector"];
            [filter setValue:OGSceneCIVector(0, 0, 0, 0) forKey:@"inputGVector"];
            [filter setValue:OGSceneCIVector(0, 0, 0, 0) forKey:@"inputBVector"];
            [filter setValue:OGSceneCIVector(0, 0, 0, alpha) forKey:@"inputAVector"];
            [filter setValue:OGSceneCIVector(red, green, blue, 0) forKey:@"inputBiasVector"];
        }
        else if ([name isEqualToString:@"hue-rotate"])
        {
            filter = ((id (*)(id, SEL, id))objc_msgSend)(filterClass, @selector(filterWithName:), @"CIHueAdjust");
            [filter setValue:@(amount * M_PI / 180) forKey:@"inputAngle"];
        }
        else if ([name isEqualToString:@"blur"])
        {
            filter = ((id (*)(id, SEL, id))objc_msgSend)(filterClass, @selector(filterWithName:), @"CIGaussianBlur");
            [filter setValue:@(amount) forKey:@"inputRadius"];
        }
        else if ([name isEqualToString:@"drop-shadow"])
        {
            UIColor *color = OGSceneColor(entry[@"color"]);
            CGFloat red = 0, green = 0, blue = 0, alpha = 1;
            [color getRed:&red green:&green blue:&blue alpha:&alpha];
            id matrix = ((id (*)(id, SEL, id))objc_msgSend)(filterClass, @selector(filterWithName:), @"CIColorMatrix");
            [matrix setValue:source forKey:@"inputImage"];
            [matrix setValue:OGSceneCIVector(0, 0, 0, red) forKey:@"inputRVector"];
            [matrix setValue:OGSceneCIVector(0, 0, 0, green) forKey:@"inputGVector"];
            [matrix setValue:OGSceneCIVector(0, 0, 0, blue) forKey:@"inputBVector"];
            [matrix setValue:OGSceneCIVector(0, 0, 0, alpha) forKey:@"inputAVector"];
            id shadow = [matrix valueForKey:@"outputImage"];
            id blur = ((id (*)(id, SEL, id))objc_msgSend)(filterClass, @selector(filterWithName:), @"CIGaussianBlur");
            [blur setValue:shadow forKey:@"inputImage"];
            [blur setValue:@(OGSceneNumber(entry[@"radius"], 0)) forKey:@"inputRadius"];
            shadow = [blur valueForKey:@"outputImage"];
            shadow = ((id (*)(id, SEL, CGAffineTransform))objc_msgSend)(shadow,
                      @selector(imageByApplyingTransform:), CGAffineTransformMakeTranslation(
                      OGSceneNumber(entry[@"x"], 0), -OGSceneNumber(entry[@"y"], 0)));
            id over = ((id (*)(id, SEL, id))objc_msgSend)(filterClass, @selector(filterWithName:),
                                                          @"CISourceOverCompositing");
            [over setValue:source forKey:@"inputImage"];
            [over setValue:shadow forKey:@"inputBackgroundImage"];
            source = [over valueForKey:@"outputImage"];
            if (source == nil)
                return nil;
            continue;
        }
        if (filter == nil)
            return nil;
        [filter setValue:source forKey:@"inputImage"];
        source = [filter valueForKey:@"outputImage"];
        if (source == nil)
            return nil;
        source = ((id (*)(id, SEL, CGRect))objc_msgSend)(source, @selector(imageByCroppingToRect:), extent);
    }
    CGImageRef output = ((CGImageRef (*)(id, SEL, id, CGRect))objc_msgSend)(
        context, @selector(createCGImage:fromRect:), source, extent);
    if (output == NULL)
        return nil;
    UIImage *result = [UIImage imageWithCGImage:output];
    CGImageRelease(output);
    return result;
}

static UIImage *OGSceneVectorBitmap(NSDictionary *node, CGSize dimensions)
{
    size_t maximum = TGAnimatedStickerCurrentTier().maximumPixelSide;
    size_t width = MAX(1, MIN(maximum, (size_t)ceilf(dimensions.width)));
    size_t height = MAX(1, MIN(maximum, (size_t)ceilf(dimensions.height)));
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width * 4, space,
                                                 kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (context == NULL)
        return nil;
    NSString *kind = node[@"kind"];
    CALayer *layer = nil;
    if ([kind isEqualToString:@"text"])
    {
        CATextLayer *text = [CATextLayer layer];
        text.string = node[@"text"];
        text.fontSize = OGSceneNumber(node[@"font_size"], 14) * width / MAX(dimensions.width, 1);
        text.foregroundColor = OGSceneColor(node[@"color"]).CGColor;
        text.alignmentMode = @{ @"left": kCAAlignmentLeft, @"center": kCAAlignmentCenter,
                                @"right": kCAAlignmentRight }[node[@"align"]];
        OGSceneApplyTextStyle(text, node);
        text.frame = CGRectMake(0, 0, width, height);
        OGSceneApplyTextContent(text, node, width / MAX(dimensions.width, 1));
        layer = text;
    }
    else
    {
        CAShapeLayer *shape = [CAShapeLayer layer];
        CGPathRef path = OGScenePath(node, CGRectMake(0, 0, width, height));
        shape.path = path;
        CGPathRelease(path);
        shape.fillColor = OGSceneColor(node[@"fill"]).CGColor;
        shape.strokeColor = OGSceneColor(node[@"stroke"]).CGColor;
        shape.lineWidth = OGSceneNumber(node[@"stroke_width"], 0) * width / MAX(dimensions.width, 1);
        layer = shape;
    }
    layer.frame = CGRectMake(0, 0, width, height);
    [layer renderInContext:context];
    CGImageRef pixels = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    if (pixels == NULL)
        return nil;
    UIImage *result = [UIImage imageWithCGImage:pixels];
    CGImageRelease(pixels);
    return result;
}

static UIImage *OGSceneCompositeBitmap(NSArray *nodes, CGSize dimensions);

static UIImage *OGSceneStaticBitmap(NSDictionary *node, CGSize dimensions)
{
    NSString *kind = node[@"kind"];
    UIImage *image = nil;
    if ([kind isEqualToString:@"group"])
        image = OGSceneCompositeBitmap(node[@"children"], dimensions);
    else if ([kind isEqualToString:@"shape"] || [kind isEqualToString:@"text"])
        image = OGSceneVectorBitmap(node, dimensions);
    else if ([kind isEqualToString:@"gradient"])
        image = OGSceneGradientBitmap(node, dimensions);
    else if ([kind isEqualToString:@"image"])
    {
        NSString *path = OGSceneLocalFile(node[@"path"]);
        CGImageRef pixels = path == nil ? NULL : OGSceneImage(path, (NSUInteger)ceilf(MAX(dimensions.width, dimensions.height)));
        if (pixels != NULL)
        {
            image = [UIImage imageWithCGImage:pixels];
            CGImageRelease(pixels);
        }
    }
    else if ([kind isEqualToString:@"mesh_image"])
    {
        NSString *path = OGSceneLocalFile(node[@"path"]);
        CGImageRef pixels = path == nil ? NULL : OGSceneMeshImage(path, node, dimensions,
                                       TGAnimatedStickerCurrentTier().maximumPixelSide);
        if (pixels != NULL)
        {
            image = [UIImage imageWithCGImage:pixels];
            CGImageRelease(pixels);
        }
    }
    return OGSceneFilteredBitmap(image, node[@"filters"]);
}

static CGBlendMode OGSceneBlendMode(NSString *name)
{
    if ([name isEqualToString:@"multiply"])
        return kCGBlendModeMultiply;
    if ([name isEqualToString:@"screen"])
        return kCGBlendModeScreen;
    if ([name isEqualToString:@"add"])
        return kCGBlendModePlusLighter;
    if ([name isEqualToString:@"darken"])
        return kCGBlendModeDarken;
    if ([name isEqualToString:@"lighten"])
        return kCGBlendModeLighten;
    if ([name isEqualToString:@"overlay"])
        return kCGBlendModeOverlay;
    return kCGBlendModeNormal;
}

static BOOL OGSceneDrawStaticNodes(CGContextRef context, NSArray *nodes, CGSize dimensions, CGSize raster)
{
    CGFloat sx = raster.width / MAX(dimensions.width, 1);
    CGFloat sy = raster.height / MAX(dimensions.height, 1);
    for (NSDictionary *node in nodes)
    {
        CGRect frame = OGSceneRect(node[@"frame"]);
        UIImage *image = OGSceneStaticBitmap(node, frame.size);
        if (image == nil)
            return NO;
        CGRect target = CGRectMake(frame.origin.x * sx, frame.origin.y * sy,
                                   frame.size.width * sx, frame.size.height * sy);
        CGContextSaveGState(context);
        CGContextTranslateCTM(context, target.origin.x, target.origin.y);
        NSDictionary *transform = node[@"transform"];
        if ([transform isKindOfClass:[NSDictionary class]])
        {
            CGPoint anchor = OGSceneTransformAnchor(transform);
            NSArray *factors = transform[@"scale"];
            BOOL scaled = [factors isKindOfClass:[NSArray class]] && factors.count == 2;
            CGContextTranslateCTM(context, target.size.width * anchor.x, target.size.height * anchor.y);
            CGContextScaleCTM(context, scaled ? OGSceneNumber(factors[0], 1) : 1, scaled ? OGSceneNumber(factors[1], 1) : 1);
            CGContextRotateCTM(context, OGSceneNumber(transform[@"rotation"], 0) * (CGFloat)M_PI / 180.0f);
            CGContextTranslateCTM(context, -target.size.width * anchor.x, -target.size.height * anchor.y);
        }
        NSDictionary *mask = node[@"mask"];
        if ([mask isKindOfClass:[NSDictionary class]])
        {
            CGPathRef path = OGScenePath(mask, CGRectMake(0, 0, target.size.width, target.size.height));
            CGContextAddPath(context, path);
            CGContextClip(context);
            CGPathRelease(path);
        }
        CGContextSetAlpha(context, OGSceneNumber(node[@"opacity"], 1));
        CGContextSetBlendMode(context, OGSceneBlendMode(node[@"blend"]));
        CGRect draw = CGRectMake(0, 0, target.size.width, target.size.height);
        if ([node[@"kind"] isEqualToString:@"image"])
        {
            CGFloat iw = CGImageGetWidth(image.CGImage);
            CGFloat ih = CGImageGetHeight(image.CGImage);
            if (![node[@"fit"] isEqualToString:@"stretch"] && iw > 0 && ih > 0)
            {
                CGFloat ratio = [node[@"fit"] isEqualToString:@"cover"] ?
                                MAX(target.size.width / iw, target.size.height / ih) :
                                MIN(target.size.width / iw, target.size.height / ih);
                draw.size = CGSizeMake(iw * ratio, ih * ratio);
                draw.origin = CGPointMake((target.size.width - draw.size.width) / 2,
                                          (target.size.height - draw.size.height) / 2);
            }
        }
        CGContextTranslateCTM(context, 0, target.size.height);
        CGContextScaleCTM(context, 1, -1);
        CGRect flipped = CGRectMake(draw.origin.x, target.size.height - CGRectGetMaxY(draw),
                                    draw.size.width, draw.size.height);
        CGContextDrawImage(context, flipped, image.CGImage);
        CGContextRestoreGState(context);
    }
    return YES;
}

static UIImage *OGSceneCompositeBitmap(NSArray *nodes, CGSize dimensions)
{
    if (![nodes isKindOfClass:[NSArray class]])
        return nil;
    size_t maximum = TGAnimatedStickerCurrentTier().maximumPixelSide;
    CGFloat scale = MIN(1, (CGFloat)maximum / MAX(dimensions.width, dimensions.height));
    size_t width = MAX(1, (size_t)ceilf(dimensions.width * scale));
    size_t height = MAX(1, (size_t)ceilf(dimensions.height * scale));
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width * 4, space,
                                                 kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (context == NULL)
        return nil;
    CGContextTranslateCTM(context, 0, height);
    CGContextScaleCTM(context, 1, -1);
    BOOL success = OGSceneDrawStaticNodes(context, nodes, dimensions, CGSizeMake(width, height));
    CGImageRef pixels = success ? CGBitmapContextCreateImage(context) : NULL;
    CGContextRelease(context);
    if (pixels == NULL)
        return nil;
    UIImage *image = [UIImage imageWithCGImage:pixels];
    CGImageRelease(pixels);
    return image;
}

static BOOL OGSceneContainsBlend(NSArray *nodes)
{
    for (NSDictionary *node in nodes)
    {
        if (![node[@"blend"] isEqualToString:@"normal"] && node[@"blend"] != nil)
            return YES;
        if ([node[@"kind"] isEqualToString:@"group"] && OGSceneContainsBlend(node[@"children"]))
            return YES;
    }
    return NO;
}

static BOOL OGSceneValueChanged(id before, id after)
{
    return (before != nil || after != nil) && ![before isEqual:after];
}

static void OGSceneStartAnimation(CAAnimation *animation, CALayer *layer, NSDictionary *description)
{
    CGFloat offset = OGSceneNumber(description[@"offset"], 0);
    if (offset <= 0)
        return;
    animation.fillMode = kCAFillModeBoth;
    animation.beginTime = [layer convertTime:CACurrentMediaTime() fromLayer:nil] - offset;
}

static BOOL OGSceneMatchingNodes(NSArray *before, NSArray *after)
{
    if (![before isKindOfClass:[NSArray class]] || before.count != after.count)
        return NO;
    for (NSUInteger index = 0; index < before.count; index++)
    {
        NSDictionary *old = before[index];
        NSDictionary *next = after[index];
        if (![old[@"kind"] isEqualToString:next[@"kind"]] ||
            OGSceneValueChanged(old[@"mode"], next[@"mode"]) ||
            OGSceneValueChanged(old[@"path"], next[@"path"]) ||
            OGSceneValueChanged(old[@"image"], next[@"image"]) ||
            OGSceneValueChanged(old[@"physics"], next[@"physics"]) ||
            OGSceneValueChanged(old[@"frame_params"][@"repeat"], next[@"frame_params"][@"repeat"]) ||
            OGSceneValueChanged(old[@"format"], next[@"format"]) ||
            OGSceneValueChanged(old[@"transform"], next[@"transform"]) ||
            ([old[@"filters"] count] == 0) != ([next[@"filters"] count] == 0))
            return NO;
        if ([old[@"kind"] isEqualToString:@"group"] && !OGSceneMatchingNodes(old[@"children"], next[@"children"]))
            return NO;
    }
    return YES;
}

static CGFloat OGSceneAnimatedNumber(NSDictionary *animation, CFTimeInterval elapsed)
{
    elapsed += OGSceneNumber(animation[@"offset"], 0);
    NSArray *times = animation[@"times"];
    NSArray *values = animation[@"values"];
    if (times.count < 2 || values.count != times.count)
        return 0;
    CGFloat duration = MAX(.01, OGSceneNumber(animation[@"duration"], 1));
    CGFloat progress = elapsed / duration;
    id repetition = animation[@"repeat"];
    BOOL autoreverse = [animation[@"autoreverse"] boolValue];
    CGFloat limit = [repetition isEqual:@"forever"] ? HUGE_VALF : OGSceneNumber(repetition, 1);
    if (progress >= limit * (autoreverse ? 2 : 1))
        progress = autoreverse ? 0 : 1;
    else
    {
        CGFloat cycle = floor(progress);
        progress -= cycle;
        if (autoreverse && ((NSUInteger)cycle % 2))
            progress = 1 - progress;
    }
    for (NSUInteger i = 1; i < times.count; i++)
    {
        CGFloat upper = OGSceneNumber(times[i], 1);
        if (progress <= upper)
        {
            CGFloat lower = OGSceneNumber(times[i - 1], 0);
            CGFloat blend = (progress - lower) / MAX(.00001, upper - lower);
            return OGSceneNumber(values[i - 1], 0) * (1 - blend) + OGSceneNumber(values[i], 0) * blend;
        }
    }
    return OGSceneNumber(values.lastObject, 0);
}

static CGFloat OGSceneCaptureComponent(NSDictionary *animation, CFTimeInterval elapsed, NSUInteger component)
{
    elapsed += OGSceneNumber(animation[@"offset"], 0);
    NSArray *times = animation[@"times"];
    NSArray *values = animation[@"values"];
    if (times.count < 2 || times.count != values.count)
        return 0;
    CGFloat duration = MAX(.01, OGSceneNumber(animation[@"duration"], 1));
    CGFloat progress = elapsed / duration;
    BOOL backwards = [animation[@"autoreverse"] boolValue];
    CGFloat repeat = [animation[@"repeat"] isEqual:@"forever"] ? HUGE_VALF : OGSceneNumber(animation[@"repeat"], 1);
    if (progress >= repeat * (backwards ? 2 : 1))
        progress = backwards ? 0 : 1;
    else
    {
        NSUInteger cycle = (NSUInteger)floor(progress);
        progress -= cycle;
        if (backwards && (cycle % 2))
            progress = 1 - progress;
    }
    for (NSUInteger index = 1; index < times.count; index++)
    {
        CGFloat upper = OGSceneNumber(times[index], 1);
        if (progress <= upper)
        {
            CGFloat lower = OGSceneNumber(times[index - 1], 0);
            CGFloat blend = (progress - lower) / MAX(.00001, upper - lower);
            id first = values[index - 1];
            id second = values[index];
            if (component != NSUIntegerMax)
            {
                first = [first isKindOfClass:[NSArray class]] && [first count] > component ? first[component] : @0;
                second = [second isKindOfClass:[NSArray class]] && [second count] > component ? second[component] : @0;
            }
            return OGSceneNumber(first, 0) * (1 - blend) + OGSceneNumber(second, 0) * blend;
        }
    }
    id last = values.lastObject;
    if (component != NSUIntegerMax)
        last = [last isKindOfClass:[NSArray class]] && [last count] > component ? last[component] : @0;
    return OGSceneNumber(last, 0);
}

@interface OGPluginSceneView ()

@property (nonatomic, strong) CALayer *sceneRoot;
@property (nonatomic, strong) NSMutableArray *animatedEntries;
@property (nonatomic, strong) NSMutableArray *emitters;
@property (nonatomic, strong) NSMutableArray *dynamicEntries;
@property (nonatomic, strong) NSMutableArray *spectrumEntries;
@property (nonatomic, strong) NSMutableArray *backdropEntries;
@property (nonatomic, strong) NSMutableArray *videoEntries;
@property (nonatomic, strong) NSDictionary *sceneDescription;
@property (nonatomic) NSUInteger generation;
@property (nonatomic) BOOL sceneActive;
@property (nonatomic) BOOL needsPlayback;
@property (nonatomic) CFTimeInterval pausedAt;
@property (nonatomic) CFTimeInterval sceneTime;
@property (nonatomic) NSUInteger pendingCaptureImages;
@property (nonatomic) BOOL captureFailed;

- (void)updatePlayback:(BOOL)active;
- (void)refreshVisibility;
- (void)advanceFrames:(CFTimeInterval)delta;
- (BOOL)isVisibleInWindow;
- (void)buildNodes:(NSArray *)nodes parent:(CALayer *)parent origin:(CGPoint)origin;
- (void)prepareBitmap:(NSDictionary *)node layer:(CALayer *)layer frame:(CGRect)frame;
- (void)prepareMesh:(NSDictionary *)node layer:(CALayer *)layer frame:(CGRect)frame;
- (void)prepareAnimation:(NSMutableDictionary *)entry;
- (void)requestFrame:(NSMutableDictionary *)entry index:(NSUInteger)index poster:(BOOL)poster;
- (void)applyAnimations:(NSArray *)animations layer:(CALayer *)layer origin:(CGPoint)origin;
- (void)advanceDynamics;
- (void)applyCaptureTimeline:(NSArray *)nodes layers:(NSArray *)layers time:(CFTimeInterval)time;
- (void)updateNodes:(NSArray *)oldNodes withNodes:(NSArray *)nodes layers:(NSArray *)layers;
- (void)advanceSpectrum;
- (void)refreshBackdrops;

@end

@interface OGPluginSceneTicker : NSObject

@property (nonatomic, strong) NSHashTable *scenes;
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic) CFTimeInterval previous;

+ (instancetype)shared;
- (void)addScene:(OGPluginSceneView *)scene;
- (void)removeScene:(OGPluginSceneView *)scene;
- (void)stopIfIdle;
- (void)tick:(NSTimer *)timer;

@end

@implementation OGPluginSceneTicker

+ (instancetype)shared
{
    static OGPluginSceneTicker *ticker;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ ticker = [[OGPluginSceneTicker alloc] init]; });
    return ticker;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        _scenes = TGWeakObjectHashTable();
    return self;
}

- (void)addScene:(OGPluginSceneView *)scene
{
    [_scenes addObject:scene];
    if (_timer == nil)
    {
        NSTimeInterval interval = 1.0 / MAX(1, TGAnimatedStickerCurrentTier().framesPerSecond);
        _previous = CACurrentMediaTime();
        _timer = [NSTimer timerWithTimeInterval:interval target:self selector:@selector(tick:) userInfo:nil repeats:YES];
        NSString *mode = TGAnimatedStickerCurrentTier().animatesWhileScrolling ? NSRunLoopCommonModes : NSDefaultRunLoopMode;
        [[NSRunLoop mainRunLoop] addTimer:_timer forMode:mode];
    }
}

- (void)removeScene:(OGPluginSceneView *)scene
{
    [_scenes removeObject:scene];
    [self stopIfIdle];
}

- (void)stopIfIdle
{
    if (_timer != nil && _scenes.allObjects.count == 0)
    {
        [_timer invalidate];
        _timer = nil;
    }
}

- (void)tick:(NSTimer *)timer
{
    CFTimeInterval now = CACurrentMediaTime();
    CFTimeInterval delta = MIN(.15, MAX(0, now - _previous));
    _previous = now;
    NSUInteger remaining = TGAnimatedStickerCurrentTier().maximumPlayingCount;
    NSArray *scenes = _scenes.allObjects;
    if (scenes.count == 0)
    {
        [self stopIfIdle];
        return;
    }
    for (OGPluginSceneView *scene in scenes)
    {
        BOOL active = remaining != 0 && [scene isVisibleInWindow];
        [scene updatePlayback:active];
        if (active)
        {
            remaining--;
            [scene advanceFrames:delta];
        }
    }
}

@end

@implementation OGPluginSceneView

+ (NSNumber *)textWidthForDescription:(NSDictionary *)description
{
    if (![description isKindOfClass:[NSDictionary class]])
        return @0;
    NSAttributedString *attributed = OGSceneTextAttributed(description, OGSceneNumber(description[@"font_size"], 14), 1, NULL);
    return @(attributed == nil ? 0 : OGSceneTextWidth(attributed));
}

+ (instancetype)viewWithDescription:(NSDictionary *)description
{
    if (![description isKindOfClass:[NSDictionary class]])
        return nil;
    return [[self alloc] initWithDescription:description];
}

- (instancetype)initWithDescription:(NSDictionary *)description
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _sceneDescription = OGSceneCachedDescription(description);
        _animatedEntries = [[NSMutableArray alloc] init];
        _emitters = [[NSMutableArray alloc] init];
        _dynamicEntries = [[NSMutableArray alloc] init];
        _spectrumEntries = [[NSMutableArray alloc] init];
        _backdropEntries = [[NSMutableArray alloc] init];
        _videoEntries = [[NSMutableArray alloc] init];
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;
        self.opaque = NO;
        _sceneRoot = [CALayer layer];
        CGPoint size = OGScenePoint(_sceneDescription[@"size"]);
        _sceneRoot.bounds = CGRectMake(0, 0, size.x, size.y);
        _sceneRoot.anchorPoint = CGPointZero;
        _sceneRoot.position = CGPointZero;
        [self.layer addSublayer:_sceneRoot];
        if (OGSceneContainsBlend(_sceneDescription[@"layers"]))
        {
            CALayer *composite = [CALayer layer];
            composite.frame = _sceneRoot.bounds;
            [_sceneRoot addSublayer:composite];
            [self prepareBitmap:@{ @"kind": @"composite", @"layers": _sceneDescription[@"layers"] }
                           layer:composite frame:_sceneRoot.bounds];
        }
        else
            [self buildNodes:_sceneDescription[@"layers"] parent:_sceneRoot origin:CGPointZero];
        _sceneRoot.speed = 0;
    }
    return self;
}

- (BOOL)updateDescription:(NSDictionary *)description
{
    if (![NSThread isMainThread] || ![description isKindOfClass:[NSDictionary class]])
        return NO;
    NSDictionary *next = OGSceneCachedDescription(description);
    if (![_sceneDescription[@"size"] isEqual:next[@"size"]] ||
        !OGSceneMatchingNodes(_sceneDescription[@"layers"], next[@"layers"]) ||
        OGSceneContainsBlend(_sceneDescription[@"layers"]) != OGSceneContainsBlend(next[@"layers"]))
        return NO;
    _captureFailed = NO;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (OGSceneContainsBlend(next[@"layers"]))
    {
        NSArray *sublayers = _sceneRoot.sublayers;
        CALayer *composite = sublayers.count > 0 ? sublayers[0] : nil;
        [self prepareBitmap:@{ @"kind": @"composite", @"layers": next[@"layers"] }
                       layer:composite frame:_sceneRoot.bounds];
    }
    else
        [self updateNodes:_sceneDescription[@"layers"] withNodes:next[@"layers"] layers:_sceneRoot.sublayers];
    _sceneDescription = next;
    [self refreshBackdrops];
    [CATransaction commit];
    return YES;
}

- (void)updateNodes:(NSArray *)oldNodes withNodes:(NSArray *)nodes layers:(NSArray *)layers
{
    NSUInteger count = MIN(nodes.count, layers.count);
    for (NSUInteger index = 0; index < count; index++)
    {
        NSDictionary *node = nodes[index];
        NSDictionary *old = oldNodes[index];
        CALayer *layer = layers[index];
        NSDictionary *transform = node[@"transform"];
        CGPoint animationOrigin = CGPointZero;
        if ([transform isKindOfClass:[NSDictionary class]] && layer.sublayers.count > 0)
        {
            CALayer *host = layer;
            layer = host.sublayers[0];
            OGScenePlaceTransformed(host, layer, OGSceneRect(node[@"frame"]), transform);
            animationOrigin = OGSceneTransformedOrigin(OGSceneRect(node[@"frame"]), transform);
        }
        else
            layer.frame = OGSceneRect(node[@"frame"]);
        layer.opacity = OGSceneNumber(node[@"opacity"], 1);
        NSString *kind = node[@"kind"];
        if (![old isEqual:node])
        {
            BOOL needsRaster = [node[@"filters"] count] > 0 ||
                               ([kind isEqualToString:@"gradient"] && ![node[@"mode"] isEqualToString:@"linear"]);
            if (needsRaster)
            {
                CGRect previousFrame = OGSceneRect(old[@"frame"]);
                if (![OGSceneRasterContents(old) isEqual:OGSceneRasterContents(node)] ||
                    !CGSizeEqualToSize(previousFrame.size, layer.bounds.size))
                    [self prepareBitmap:node layer:layer frame:layer.frame];
            }
            else if ([kind isEqualToString:@"image"])
            {
                layer.contentsGravity = [node[@"fit"] isEqualToString:@"cover"] ? kCAGravityResizeAspectFill :
                                        [node[@"fit"] isEqualToString:@"contain"] ? kCAGravityResizeAspect :
                                        kCAGravityResize;
            }
            else if ([kind isEqualToString:@"shape"])
            {
                CAShapeLayer *shape = (CAShapeLayer *)layer;
                CGPathRef path = OGScenePath(node, CGRectMake(0, 0, layer.bounds.size.width, layer.bounds.size.height));
                shape.path = path;
                CGPathRelease(path);
                UIColor *__attribute__((objc_precise_lifetime)) fill = OGSceneColor(node[@"fill"]);
                UIColor *__attribute__((objc_precise_lifetime)) stroke = OGSceneColor(node[@"stroke"]);
                shape.fillColor = fill.CGColor;
                shape.strokeColor = [node[@"stroke_colors"] count] >= 2 ? [UIColor clearColor].CGColor : stroke.CGColor;
                shape.lineWidth = OGSceneNumber(node[@"stroke_width"], 0);
                OGSceneApplyGradientStroke(layer, node);
            }
            else if ([kind isEqualToString:@"backdrop"])
            {
                for (NSUInteger entryIndex = 0; entryIndex < _backdropEntries.count; entryIndex++)
                {
                    NSDictionary *entry = _backdropEntries[entryIndex];
                    if (entry[@"layer"] == layer)
                    {
                        _backdropEntries[entryIndex] = @{ @"layer": layer, @"radius": node[@"radius"] ?: @8 };
                        break;
                    }
                }
            }
            else if ([kind isEqualToString:@"text"])
            {
                CATextLayer *text = (CATextLayer *)layer;
                text.string = node[@"text"];
                text.fontSize = OGSceneNumber(node[@"font_size"], 14);
                text.foregroundColor = OGSceneColor(node[@"color"]).CGColor;
                OGSceneApplyTextStyle(text, node);
                OGSceneApplyTextContent(text, node, 1);
            }
            else if ([kind isEqualToString:@"gradient"] && [node[@"mode"] isEqualToString:@"linear"])
            {
                CAGradientLayer *gradient = (CAGradientLayer *)layer;
                NSMutableArray *colors = [[NSMutableArray alloc] init];
                for (NSString *entry in node[@"colors"])
                    [colors addObject:(id)OGSceneColor(entry).CGColor];
                gradient.colors = colors;
                gradient.locations = node[@"locations"];
                gradient.startPoint = OGScenePoint(node[@"start"]);
                gradient.endPoint = OGScenePoint(node[@"end"]);
            }
            else if ([kind isEqualToString:@"mesh_image"])
            {
                [self prepareMesh:node layer:layer frame:layer.frame];
                layer.shadowColor = OGSceneColor(node[@"glow_color"]).CGColor;
                layer.shadowOpacity = OGSceneNumber(node[@"glow"], 0);
                layer.shadowRadius = OGSceneNumber(node[@"glow_radius"], 0);
            }
            else if ([kind isEqualToString:@"particles"])
            {
                if ([node[@"physics"] isEqualToString:@"frame"])
                {
                    for (NSMutableDictionary *dynamic in _dynamicEntries)
                        if (dynamic[@"container"] == layer)
                            dynamic[@"node"] = node;
                }
                else
                {
                    CAEmitterLayer *emitter = (CAEmitterLayer *)layer;
                    NSArray *cells = emitter.emitterCells;
                    if (cells.count > 0)
                    {
                        CAEmitterCell *cell = [cells[0] copy];
                        cell.birthRate = OGSceneNumber(node[@"birth_rate"], 3);
                        cell.lifetime = OGSceneNumber(node[@"lifetime"], 4);
                        cell.velocity = OGSceneNumber(node[@"velocity"], 25);
                        cell.scale = OGSceneNumber(node[@"scale"], .4);
                        cell.spin = OGSceneNumber(node[@"spin"], 0);
                        cell.yAcceleration = OGSceneNumber(node[@"gravity"], 0);
                        cell.color = OGSceneColor(node[@"color"]).CGColor;
                        emitter.emitterCells = @[cell];
                        for (NSMutableDictionary *dynamic in _dynamicEntries)
                            if (dynamic[@"emitter"] == emitter)
                            {
                                dynamic[@"node"] = node;
                                dynamic[@"cell"] = cell;
                            }
                    }
                }
            }
            NSDictionary *maskDescription = node[@"mask"];
            if (maskDescription == nil && [kind isEqualToString:@"image"] && [node[@"fit"] isEqualToString:@"cover"])
                maskDescription = @{ @"shape": @"rect" };
            if ([maskDescription isKindOfClass:[NSDictionary class]])
            {
                CAShapeLayer *mask = [CAShapeLayer layer];
                mask.frame = CGRectMake(0, 0, layer.bounds.size.width, layer.bounds.size.height);
                CGPathRef path = OGScenePath(maskDescription, mask.bounds);
                mask.path = path;
                CGPathRelease(path);
                layer.mask = mask;
            }
            else
                layer.mask = nil;
            for (NSDictionary *animation in old[@"animations"])
                [layer removeAnimationForKey:animation[@"property"]];
            [layer removeAnimationForKey:@"frame.bounds"];
            [layer removeAnimationForKey:@"frame.position"];
            [self applyAnimations:node[@"animations"] layer:layer origin:animationOrigin];
        }
        if ([kind isEqualToString:@"group"])
            [self updateNodes:old[@"children"] withNodes:node[@"children"] layers:layer.sublayers];
    }
}

- (void)applyAnimations:(NSArray *)animations layer:(CALayer *)layer origin:(CGPoint)origin
{
    for (NSDictionary *description in animations)
    {
        NSString *property = description[@"property"];
        if ([property isEqualToString:@"frame"])
        {
            CAKeyframeAnimation *bounds = [CAKeyframeAnimation animationWithKeyPath:@"bounds"];
            CAKeyframeAnimation *position = [CAKeyframeAnimation animationWithKeyPath:@"position"];
            NSMutableArray *rectangles = [[NSMutableArray alloc] init];
            NSMutableArray *centers = [[NSMutableArray alloc] init];
            for (NSArray *value in description[@"values"])
            {
                CGRect rect = OGSceneRect(value);
                [rectangles addObject:[NSValue valueWithCGRect:CGRectMake(0, 0, rect.size.width, rect.size.height)]];
                [centers addObject:[NSValue valueWithCGPoint:CGPointMake(rect.origin.x + rect.size.width / 2 + origin.x,
                                                                       rect.origin.y + rect.size.height / 2 + origin.y)]];
            }
            for (CAKeyframeAnimation *animation in @[bounds, position])
            {
                animation.values = animation == bounds ? rectangles : centers;
                animation.keyTimes = description[@"times"];
                animation.duration = OGSceneNumber(description[@"duration"], 1);
                animation.repeatCount = [description[@"repeat"] isEqual:@"forever"] ? HUGE_VALF : OGSceneNumber(description[@"repeat"], 1);
                animation.autoreverses = [description[@"autoreverse"] boolValue];
                animation.removedOnCompletion = NO;
                animation.fillMode = kCAFillModeForwards;
                OGSceneStartAnimation(animation, layer, description);
            }
            [layer addAnimation:bounds forKey:@"frame.bounds"];
            [layer addAnimation:position forKey:@"frame.position"];
            continue;
        }
        if ([@[@"birth_rate", @"velocity", @"gravity", @"scatter", @"swirl", @"chaos", @"particle_scale", @"particle_spin"] containsObject:property])
            continue;
        if ([property isEqualToString:@"corner_radius"])
        {
            CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:@"path"];
            NSMutableArray *paths = [[NSMutableArray alloc] init];
            for (NSNumber *radius in description[@"values"])
            {
                CGPathRef path = OGScenePath(@{ @"shape": @"roundrect", @"corner_radius": radius },
                                            CGRectMake(0, 0, layer.bounds.size.width, layer.bounds.size.height));
                [paths addObject:(__bridge id)path];
                CGPathRelease(path);
            }
            animation.values = paths;
            animation.keyTimes = description[@"times"];
            animation.duration = OGSceneNumber(description[@"duration"], 1);
            animation.repeatCount = [description[@"repeat"] isEqual:@"forever"] ? HUGE_VALF : OGSceneNumber(description[@"repeat"], 1);
            animation.autoreverses = [description[@"autoreverse"] boolValue];
            animation.removedOnCompletion = NO;
            animation.fillMode = kCAFillModeForwards;
            OGSceneStartAnimation(animation, layer, description);
            [layer addAnimation:animation forKey:@"corner_radius"];
            continue;
        }
        NSString *keyPath = @{ @"position": @"position", @"scale": @"transform.scale",
                               @"rotation": @"transform.rotation.z", @"opacity": @"opacity",
                               @"stroke_width": @"lineWidth", @"corner_radius": @"cornerRadius",
                               @"color": [layer isKindOfClass:[CAShapeLayer class]] ? @"fillColor" :
                                         ([layer isKindOfClass:[CATextLayer class]] ? @"foregroundColor" : @"backgroundColor") }[property];
        if (keyPath == nil)
            continue;
        CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:keyPath];
        NSMutableArray *values = [[NSMutableArray alloc] init];
        for (id value in description[@"values"])
        {
            if ([property isEqualToString:@"position"])
            {
                CGPoint point = OGScenePoint(value);
                [values addObject:[NSValue valueWithCGPoint:CGPointMake(point.x + origin.x, point.y + origin.y)]];
            }
            else if ([property isEqualToString:@"color"])
            {
                UIColor *color = OGSceneColor(value);
                if (color != nil)
                    [values addObject:(id)color.CGColor];
            }
            else
                [values addObject:value];
        }
        if (values.count != [description[@"times"] count])
            continue;
        animation.values = values;
        animation.keyTimes = description[@"times"];
        animation.duration = OGSceneNumber(description[@"duration"], 1);
        animation.repeatCount = [description[@"repeat"] isEqual:@"forever"] ? HUGE_VALF : OGSceneNumber(description[@"repeat"], 1);
        animation.autoreverses = [description[@"autoreverse"] boolValue];
        animation.removedOnCompletion = NO;
        animation.fillMode = kCAFillModeForwards;
        OGSceneStartAnimation(animation, layer, description);
        [layer addAnimation:animation forKey:property];
    }
}

- (void)prepareBitmap:(NSDictionary *)node layer:(CALayer *)layer frame:(CGRect)frame
{
    __weak OGPluginSceneView *weakSelf = self;
    NSString *kind = node[@"kind"];
    NSString *path = [kind isEqualToString:@"image"] ? OGSceneLocalFile(node[@"path"]) : nil;
    if ([kind isEqualToString:@"image"] && path == nil)
        return;
    NSString *cacheKey = [NSString stringWithFormat:@"filtered:%@:%@:%@", OGSceneRasterContents(node), NSStringFromCGSize(frame.size),
                          path == nil ? @"" : OGSceneAnimationKey(path)];
    layer.name = cacheKey;
    UIImage *cached = [node[@"filters"] count] == 0 && ![kind isEqualToString:@"composite"] ?
                       nil : [OGSceneBitmapCache() objectForKey:cacheKey];
    if (cached != nil)
    {
        layer.contents = (id)cached.CGImage;
        return;
    }
    _pendingCaptureImages++;
    NSUInteger side = (NSUInteger)ceilf(MAX(frame.size.width, frame.size.height) * [UIScreen mainScreen].scale);
    [[OGStickerWorker preparationWorker] perform:^
    {
        @autoreleasepool
        {
            UIImage *image = [kind isEqualToString:@"composite"] ? OGSceneCompositeBitmap(node[@"layers"], frame.size) :
                             [kind isEqualToString:@"gradient"] ? OGSceneGradientBitmap(node, frame.size) :
                             ([kind isEqualToString:@"shape"] || [kind isEqualToString:@"text"] ?
                              OGSceneVectorBitmap(node, frame.size) : nil);
            if (path != nil)
            {
                CGImageRef pixels = OGSceneImage(path, side);
                if (pixels != NULL)
                {
                    image = [UIImage imageWithCGImage:pixels];
                    CGImageRelease(pixels);
                }
            }
            if ([node[@"filters"] count] > 0)
            {
                image = OGSceneFilteredBitmap(image, node[@"filters"]);
            }
            if (image != nil && ([node[@"filters"] count] > 0 || [kind isEqualToString:@"composite"]))
                [OGSceneBitmapCache() setObject:image forKey:cacheKey
                                          cost:CGImageGetWidth(image.CGImage) * CGImageGetHeight(image.CGImage) * 4];
            dispatch_async(dispatch_get_main_queue(), ^
            {
                OGPluginSceneView *strongSelf = weakSelf;
                if (strongSelf == nil)
                    return;
                if (strongSelf.pendingCaptureImages > 0)
                    strongSelf.pendingCaptureImages--;
                if (![layer.name isEqualToString:cacheKey])
                    return;
                if (image != nil)
                    layer.contents = (id)image.CGImage;
                else
                    strongSelf.captureFailed = YES;
            });
        }
    }];
}

- (void)prepareMesh:(NSDictionary *)node layer:(CALayer *)layer frame:(CGRect)frame
{
    NSString *path = OGSceneLocalFile(node[@"path"]);
    if (path == nil)
        return;
    NSUInteger side = MIN(512, TGAnimatedStickerCurrentTier().maximumPixelSide);
    NSString *key = [NSString stringWithFormat:@"mesh:%@:%@:%lu", OGSceneAnimationKey(path), node, (unsigned long)side];
    layer.name = key;
    UIImage *cached = [OGSceneBitmapCache() objectForKey:key];
    if (cached != nil)
    {
        layer.contents = (id)cached.CGImage;
        return;
    }
    _pendingCaptureImages++;
    __weak OGPluginSceneView *weakSelf = self;
    [[OGStickerWorker preparationWorker] perform:^
    {
        @autoreleasepool
        {
            CGImageRef result = OGSceneMeshImage(path, node, frame.size, side);
            UIImage *image = nil;
            if (result != NULL)
            {
                image = [UIImage imageWithCGImage:result];
                NSUInteger cost = CGImageGetWidth(result) * CGImageGetHeight(result) * 4;
                CGImageRelease(result);
                image = OGSceneFilteredBitmap(image, node[@"filters"]);
                if (image != nil)
                    [OGSceneBitmapCache() setObject:image forKey:key cost:cost];
            }
            dispatch_async(dispatch_get_main_queue(), ^
            {
                OGPluginSceneView *strongSelf = weakSelf;
                if (strongSelf == nil)
                    return;
                if (strongSelf.pendingCaptureImages > 0)
                    strongSelf.pendingCaptureImages--;
                if (![layer.name isEqualToString:key])
                    return;
                if (image != nil)
                    layer.contents = (id)image.CGImage;
                else
                    strongSelf.captureFailed = YES;
            });
        }
    }];
}

- (void)prepareAnimation:(NSMutableDictionary *)entry
{
    NSString *path = entry[@"path"];
    CGRect frame = [entry[@"frame"] CGRectValue];
    CGFloat side = MIN(TGAnimatedStickerCurrentTier().maximumPixelSide, MAX(frame.size.width, frame.size.height) * [UIScreen mainScreen].scale);
    CGFloat factor = side / MAX(frame.size.width, frame.size.height);
    CGSize size = CGSizeMake(MAX(1, floor(frame.size.width * factor)), MAX(1, floor(frame.size.height * factor)));
    TGAnimatedStickerFrames *frames = [TGAnimatedStickerFrames framesWithKey:OGSceneAnimationKey(path) filePath:path pixelSize:size];
    if (frames == nil)
        return;
    entry[@"frames"] = frames;
    entry[@"index"] = @0;
    entry[@"elapsed"] = @0.0;
    [self requestFrame:entry index:0 poster:YES];
    NSUInteger generation = _generation;
    __weak OGPluginSceneView *weakSelf = self;
    [[OGStickerWorker preparationWorker] perform:^
    {
        @autoreleasepool
        {
            [frames renderRemainingFramesCancelled:^bool
            {
                OGPluginSceneView *strongSelf = weakSelf;
                return strongSelf == nil || strongSelf.generation != generation || !strongSelf.sceneActive;
            }];
        }
    }];
}

- (void)requestFrame:(NSMutableDictionary *)entry index:(NSUInteger)index poster:(BOOL)poster
{
    if ([entry[@"busy"] boolValue])
        return;
    TGAnimatedStickerFrames *frames = entry[@"frames"];
    if (frames == nil)
        return;
    entry[@"busy"] = @YES;
    NSUInteger generation = _generation;
    __weak OGPluginSceneView *weakSelf = self;
    dispatch_async(TGAnimatedStickerRenderQueue(), ^
    {
        @autoreleasepool
        {
            CGImageRef image = poster ? [frames copyPosterImage] : [frames copyImageForFrame:index];
            NSUInteger count = [frames frameCount];
            id retained = (__bridge_transfer id)image;
            dispatch_async(dispatch_get_main_queue(), ^
            {
                OGPluginSceneView *strongSelf = weakSelf;
                if (strongSelf == nil || strongSelf.generation != generation || !strongSelf.sceneActive || entry[@"frames"] != frames)
                    return;
                entry[@"busy"] = @NO;
                if (retained != nil)
                {
                    ((CALayer *)entry[@"layer"]).contents = retained;
                    entry[@"index"] = @(index);
                }
                entry[@"count"] = @(count);
            });
        }
    });
}

- (void)buildNodes:(NSArray *)nodes parent:(CALayer *)parent origin:(CGPoint)origin
{
    if (![nodes isKindOfClass:[NSArray class]])
        return;
    for (NSDictionary *node in nodes)
    {
        if (![node isKindOfClass:[NSDictionary class]])
            continue;
        CGRect frame = OGSceneRect(node[@"frame"]);
        if (frame.size.width <= 0 || frame.size.height <= 0)
            continue;
        NSString *kind = node[@"kind"];
        if ([node[@"animations"] count] != 0 || [kind isEqualToString:@"particles"] || [kind isEqualToString:@"spectrum"] ||
            [kind isEqualToString:@"video"] ||
            ([kind isEqualToString:@"image"] && ([@[@"gif", @"webp", @"apng", @"tgs", @"webm"] containsObject:node[@"format"]])))
            _needsPlayback = YES;
        CALayer *layer = [CALayer layer];
        BOOL filtered = [node[@"filters"] count] > 0;
        if (filtered && ([@[@"shape", @"text", @"gradient", @"image"] containsObject:kind]))
        {
            [self prepareBitmap:node layer:layer frame:frame];
            layer.contentsGravity = [kind isEqualToString:@"image"] ?
                                    ([node[@"fit"] isEqualToString:@"cover"] ? kCAGravityResizeAspectFill :
                                     [node[@"fit"] isEqualToString:@"contain"] ? kCAGravityResizeAspect : kCAGravityResize) :
                                    kCAGravityResize;
        }
        else if ([kind isEqualToString:@"shape"])
        {
            CAShapeLayer *shape = [CAShapeLayer layer];
            CGPathRef path = OGScenePath(node, CGRectMake(0, 0, frame.size.width, frame.size.height));
            shape.path = path;
            CGPathRelease(path);
            UIColor *__attribute__((objc_precise_lifetime)) fill = OGSceneColor(node[@"fill"]);
            UIColor *__attribute__((objc_precise_lifetime)) stroke = OGSceneColor(node[@"stroke"]);
            shape.fillColor = fill.CGColor;
            shape.strokeColor = [node[@"stroke_colors"] count] >= 2 ? [UIColor clearColor].CGColor : stroke.CGColor;
            shape.lineWidth = OGSceneNumber(node[@"stroke_width"], 0);
            layer = shape;
            layer.frame = frame;
            OGSceneApplyGradientStroke(layer, node);
        }
        else if ([kind isEqualToString:@"backdrop"])
        {
            [_backdropEntries addObject:@{ @"layer": layer, @"frame": [NSValue valueWithCGRect:frame],
                                           @"radius": node[@"radius"] ?: @8 }];
        }
        else if ([kind isEqualToString:@"video"])
        {
            NSString *path = OGSceneLocalVideo(node[@"path"]);
            if (path != nil)
            {
                AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:path] options:nil];
                AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
                AVPlayer *player = [AVPlayer playerWithPlayerItem:item];
                AVPlayerLayer *video = [AVPlayerLayer playerLayerWithPlayer:player];
                video.videoGravity = [node[@"fit"] isEqualToString:@"contain"] ? AVLayerVideoGravityResizeAspect :
                                     [node[@"fit"] isEqualToString:@"stretch"] ? AVLayerVideoGravityResize :
                                     AVLayerVideoGravityResizeAspectFill;
                layer = video;
                NSMutableDictionary *entry = [@{ @"player": player, @"asset": asset,
                                                  @"item": item, @"ready": @NO } mutableCopy];
                [_videoEntries addObject:entry];
                __weak OGPluginSceneView *weakSelf = self;
                [asset loadValuesAsynchronouslyForKeys:@[@"tracks"] completionHandler:^{
                    dispatch_async(dispatch_get_main_queue(), ^{
                        OGPluginSceneView *strongSelf = weakSelf;
                        if (strongSelf == nil || ![strongSelf.videoEntries containsObject:entry])
                            return;
                        NSError *error = nil;
                        if ([asset statusOfValueForKey:@"tracks" error:&error] != AVKeyValueStatusLoaded)
                            return;
                        NSMutableArray *muted = [NSMutableArray array];
                        for (AVAssetTrack *track in [asset tracksWithMediaType:AVMediaTypeAudio])
                        {
                            AVMutableAudioMixInputParameters *parameters = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
                            [parameters setVolume:0 atTime:kCMTimeZero];
                            [muted addObject:parameters];
                        }
                        AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
                        mix.inputParameters = muted;
                        item.audioMix = mix;
                        entry[@"ready"] = @YES;
                        if (strongSelf.sceneActive)
                            [player play];
                    });
                }];
            }
        }
        else if ([kind isEqualToString:@"spectrum"])
        {
            CAShapeLayer *spectrum = [CAShapeLayer layer];
            spectrum.fillColor = OGSceneColor(node[@"color"]).CGColor;
            spectrum.lineWidth = 0;
            [_spectrumEntries addObject:@{ @"layer": spectrum, @"frame": [NSValue valueWithCGRect:frame],
                                           @"bars": node[@"bars"] ?: @16 }];
            layer = spectrum;
        }
        else if ([kind isEqualToString:@"gradient"] && [node[@"mode"] isEqualToString:@"linear"])
        {
            CAGradientLayer *gradient = [CAGradientLayer layer];
            NSMutableArray *colors = [[NSMutableArray alloc] init];
            for (NSString *hex in node[@"colors"])
            {
                UIColor *color = OGSceneColor(hex);
                if (color != nil)
                    [colors addObject:(id)color.CGColor];
            }
            if (colors.count > 1)
                gradient.colors = colors;
            gradient.locations = node[@"locations"];
            gradient.startPoint = OGScenePoint(node[@"start"]);
            gradient.endPoint = OGScenePoint(node[@"end"]);
            layer = gradient;
        }
        else if ([kind isEqualToString:@"gradient"])
            [self prepareBitmap:node layer:layer frame:frame];
        else if ([kind isEqualToString:@"text"])
        {
            CATextLayer *text = [CATextLayer layer];
            text.string = node[@"text"];
            OGSceneApplyTextStyle(text, node);
            text.fontSize = OGSceneNumber(node[@"font_size"], 14);
            text.foregroundColor = OGSceneColor(node[@"color"]).CGColor;
            text.alignmentMode = @{ @"left": kCAAlignmentLeft, @"center": kCAAlignmentCenter,
                                    @"right": kCAAlignmentRight }[node[@"align"]];
            text.contentsScale = [UIScreen mainScreen].scale;
            text.frame = frame;
            OGSceneApplyTextContent(text, node, 1);
            layer = text;
        }
        else if ([kind isEqualToString:@"mesh_image"])
        {
            [self prepareMesh:node layer:layer frame:frame];
            layer.contentsGravity = kCAGravityResize;
            if (OGSceneNumber(node[@"glow"], 0) > 0)
            {
                layer.shadowColor = OGSceneColor(node[@"glow_color"]).CGColor;
                layer.shadowOpacity = OGSceneNumber(node[@"glow"], 0);
                layer.shadowRadius = OGSceneNumber(node[@"glow_radius"], 4);
            }
        }
        else if ([kind isEqualToString:@"image"])
        {
            NSString *format = node[@"format"];
            NSString *file = OGSceneLocalFile(node[@"path"]);
            if (([format isEqualToString:@"tgs"] || [format isEqualToString:@"webm"] || [OGSceneAnimatedSource supportsFormat:format]) && file != nil)
                [_animatedEntries addObject:[@{ @"path": file, @"frame": [NSValue valueWithCGRect:frame], @"layer": layer } mutableCopy]];
            else if ([format isEqualToString:@"png"] || [format isEqualToString:@"jpg"] || [format isEqualToString:@"jpeg"])
                [self prepareBitmap:node layer:layer frame:frame];
            if ([node[@"fit"] isEqualToString:@"cover"])
                layer.contentsGravity = kCAGravityResizeAspectFill;
            else if ([node[@"fit"] isEqualToString:@"contain"])
                layer.contentsGravity = kCAGravityResizeAspect;
            else
                layer.contentsGravity = kCAGravityResize;
            if ([node[@"pixelated"] boolValue])
            {
                layer.magnificationFilter = kCAFilterNearest;
                layer.minificationFilter = kCAFilterNearest;
            }
        }
        else if ([kind isEqualToString:@"particles"] && [node[@"physics"] isEqualToString:@"frame"])
        {
            CALayer *container = [CALayer layer];
            NSDictionary *parameters = node[@"frame_params"];
            NSUInteger count = MIN(64, (NSUInteger)OGSceneNumber(parameters[@"repeat"], 12));
            NSMutableArray *sprites = [[NSMutableArray alloc] initWithCapacity:count];
            for (NSUInteger i = 0; i < count; i++)
            {
                CALayer *sprite = [CALayer layer];
                sprite.contents = (id)OGSceneParticleSprite().CGImage;
                sprite.bounds = CGRectMake(0, 0, 16, 16);
                [container addSublayer:sprite];
                [sprites addObject:sprite];
            }
            NSMutableDictionary *entry = [@{ @"container": container, @"node": node,
                                             @"sprites": sprites, @"pixel_width": @48,
                                             @"pixel_height": @48 } mutableCopy];
            [_dynamicEntries addObject:entry];
            NSString *imagePath = OGSceneLocalFile(node[@"image"]);
            if (imagePath != nil)
            {
                _pendingCaptureImages++;
                __weak OGPluginSceneView *weakSelf = self;
                [[OGStickerWorker preparationWorker] perform:^
                {
                    CGImageRef pixels = OGSceneImage(imagePath, 128);
                    CGImageRef tinted = pixels == NULL ? NULL :
                                        OGSceneTintedParticleImage(pixels, OGSceneColor(node[@"color"]));
                    if (pixels != NULL)
                        CGImageRelease(pixels);
                    UIImage *image = tinted == NULL ? nil : [UIImage imageWithCGImage:tinted];
                    if (tinted != NULL)
                        CGImageRelease(tinted);
                    dispatch_async(dispatch_get_main_queue(), ^
                    {
                        OGPluginSceneView *strongSelf = weakSelf;
                        if (strongSelf == nil)
                            return;
                        if (strongSelf.pendingCaptureImages > 0)
                            strongSelf.pendingCaptureImages--;
                        if ([strongSelf.dynamicEntries indexOfObjectIdenticalTo:entry] == NSNotFound ||
                            ![entry[@"node"][@"image"] isEqualToString:imagePath])
                            return;
                        if (image == nil)
                        {
                            strongSelf.captureFailed = YES;
                            return;
                        }
                        entry[@"image"] = image;
                        entry[@"pixel_width"] = @(image.size.width);
                        entry[@"pixel_height"] = @(image.size.height);
                        for (CALayer *sprite in sprites)
                            sprite.contents = (id)image.CGImage;
                    });
                }];
            }
            layer = container;
        }
        else if ([kind isEqualToString:@"particles"])
        {
            CAEmitterLayer *emitter = [CAEmitterLayer layer];
            emitter.emitterShape = @"rectangle";
            emitter.emitterMode = @"surface";
            emitter.emitterPosition = CGPointMake(frame.size.width / 2, frame.size.height / 2);
            emitter.emitterSize = frame.size;
            CAEmitterCell *cell = [CAEmitterCell emitterCell];
            cell.birthRate = OGSceneNumber(node[@"birth_rate"], 3);
            cell.lifetime = OGSceneNumber(node[@"lifetime"], 4);
            cell.velocity = OGSceneNumber(node[@"velocity"], 25);
            cell.scale = OGSceneNumber(node[@"scale"], .4);
            cell.spin = OGSceneNumber(node[@"spin"], 0);
            cell.yAcceleration = OGSceneNumber(node[@"gravity"], 0);
            cell.velocityRange = fabs(OGSceneNumber(node[@"velocity"], 25)) * OGSceneNumber(node[@"chaos"], 0);
            cell.spinRange = fabs(OGSceneNumber(node[@"spin"], 0)) * OGSceneNumber(node[@"chaos"], 0);
            cell.scaleRange = OGSceneNumber(node[@"scale"], .4) * OGSceneNumber(node[@"twinkle"], 0);
            cell.emissionRange = OGSceneNumber(node[@"scatter"], 0) * M_PI / 180.0f;
            cell.emissionLongitude = OGSceneNumber(node[@"course"], 0) * M_PI / 180.0f;
            if ([node[@"flow"] isEqualToString:@"in"])
                cell.emissionLongitude += M_PI;
            if (![node[@"flow"] isEqualToString:@"course"])
            {
                emitter.emitterShape = @"circle";
                emitter.emitterMode = @"outline";
            }
            emitter.emitterSize = CGSizeMake(frame.size.width * OGSceneNumber(node[@"field"], 1),
                                             frame.size.height * OGSceneNumber(node[@"field"], 1));
            cell.color = OGSceneColor(node[@"color"]).CGColor;
            cell.contents = (id)OGSceneParticleSprite().CGImage;
            emitter.emitterCells = @[cell];
            NSString *imagePath = OGSceneLocalFile(node[@"image"]);
            if (imagePath != nil)
            {
                NSUInteger generation = _generation;
                __weak OGPluginSceneView *weakSelf = self;
                [[OGStickerWorker preparationWorker] perform:^
                {
                    CGImageRef pixels = OGSceneImage(imagePath, 128);
                    if (pixels == NULL)
                        return;
                    UIImage *image = [UIImage imageWithCGImage:pixels];
                    CGImageRelease(pixels);
                    dispatch_async(dispatch_get_main_queue(), ^
                    {
                        OGPluginSceneView *strongSelf = weakSelf;
                        if (strongSelf == nil || strongSelf.generation != generation)
                            return;
                        CAEmitterCell *textured = [cell copy];
                        textured.contents = (id)image.CGImage;
                        emitter.emitterCells = @[textured];
                        for (NSMutableDictionary *dynamic in strongSelf.dynamicEntries)
                            if (dynamic[@"emitter"] == emitter)
                                dynamic[@"cell"] = textured;
                    });
                }];
            }
            [_emitters addObject:emitter];
            BOOL dynamic = fabs(OGSceneNumber(node[@"swirl"], 0)) > .00001f;
            for (NSDictionary *animation in node[@"animations"])
                if ([@[@"birth_rate", @"velocity", @"gravity", @"scatter", @"swirl", @"chaos", @"particle_scale", @"particle_spin"] containsObject:animation[@"property"]])
                    dynamic = YES;
            if (dynamic)
                [_dynamicEntries addObject:[@{ @"emitter": emitter, @"cell": cell, @"node": node } mutableCopy]];
            layer = emitter;
        }
        layer.frame = frame;
        layer.opacity = OGSceneNumber(node[@"opacity"], 1);
        NSDictionary *maskDescription = node[@"mask"];
        if (maskDescription == nil && [kind isEqualToString:@"image"] && [node[@"fit"] isEqualToString:@"cover"])
            maskDescription = @{ @"shape": @"rect" };
        if ([maskDescription isKindOfClass:[NSDictionary class]])
        {
            CAShapeLayer *mask = [CAShapeLayer layer];
            mask.frame = CGRectMake(0, 0, frame.size.width, frame.size.height);
            CGPathRef path = OGScenePath(maskDescription, mask.bounds);
            mask.path = path;
            CGPathRelease(path);
            layer.mask = mask;
        }
        NSDictionary *transform = node[@"transform"];
        CALayer *host = layer;
        CGPoint animationOrigin = CGPointZero;
        if ([transform isKindOfClass:[NSDictionary class]])
        {
            host = [CALayer layer];
            [host addSublayer:layer];
            OGScenePlaceTransformed(host, layer, frame, transform);
            animationOrigin = OGSceneTransformedOrigin(frame, transform);
        }
        [parent addSublayer:host];
        [self applyAnimations:node[@"animations"] layer:layer origin:animationOrigin];
        if ([kind isEqualToString:@"group"])
            [self buildNodes:node[@"children"] parent:layer origin:CGPointMake(origin.x + frame.origin.x, origin.y + frame.origin.y)];
    }
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGPoint size = OGScenePoint(_sceneDescription[@"size"]);
    if (size.x < 1 || size.y < 1)
        return;
    CGFloat sx = self.bounds.size.width / size.x;
    CGFloat sy = self.bounds.size.height / size.y;
    _sceneRoot.transform = CATransform3DMakeScale(sx, sy, 1);
    [self refreshBackdrops];
}

- (void)didMoveToSuperview
{
    [super didMoveToSuperview];
    [self setNeedsLayout];
}

- (void)refreshBackdrops
{
    if (![NSThread isMainThread] || self.superview == nil || _backdropEntries.count == 0)
        return;
    CGPoint dimensions = OGScenePoint(_sceneDescription[@"size"]);
    if (dimensions.x <= 0 || dimensions.y <= 0 || self.bounds.size.width <= 0 || self.bounds.size.height <= 0)
        return;
    CGFloat sx = self.bounds.size.width / dimensions.x;
    CGFloat sy = self.bounds.size.height / dimensions.y;
    BOOL hidden = self.layer.hidden;
    for (NSDictionary *entry in _backdropEntries)
    {
        CALayer *target = entry[@"layer"];
        CGRect frame = [_sceneRoot convertRect:target.bounds fromLayer:target];
        CGRect local = CGRectIntersection(self.bounds, CGRectMake(frame.origin.x * sx, frame.origin.y * sy,
                                                                  frame.size.width * sx, frame.size.height * sy));
        if (CGRectIsEmpty(local) || local.size.width > 512 || local.size.height > 640)
            continue;
        CGRect region = [self convertRect:local toView:self.superview];
        if (region.size.width <= 0 || region.size.height <= 0)
            continue;
        @autoreleasepool
        {
            UIGraphicsBeginImageContextWithOptions(region.size, NO, 1);
            CGContextRef context = UIGraphicsGetCurrentContext();
            if (context != NULL)
            {
                CGContextTranslateCTM(context, -region.origin.x, -region.origin.y);
                self.layer.hidden = YES;
                [self.superview.layer renderInContext:context];
                self.layer.hidden = hidden;
                UIImage *snapshot = UIGraphicsGetImageFromCurrentImageContext();
                UIImage *blurred = OGSceneFilteredBitmap(snapshot,
                    @[ @{ @"type": @"blur", @"amount": entry[@"radius"] } ]);
                target.contents = (id)(blurred ?: snapshot).CGImage;
                target.contentsGravity = kCAGravityResize;
            }
            UIGraphicsEndImageContext();
        }
    }
    self.layer.hidden = hidden;
}

- (BOOL)isVisibleInWindow
{
    if (self.window == nil || self.hidden || self.alpha <= .001f || self.bounds.size.width < 1 || self.bounds.size.height < 1)
        return NO;
    CGRect rect = [self convertRect:self.bounds toView:self.window];
    return CGRectIntersectsRect(rect, self.window.bounds);
}

- (void)updatePlayback:(BOOL)active
{
    if (_sceneActive == active)
        return;
    _sceneActive = active;
    if (!active)
    {
        _pausedAt = [_sceneRoot convertTime:CACurrentMediaTime() fromLayer:nil];
        _sceneRoot.speed = 0;
        _sceneRoot.timeOffset = _pausedAt;
        _generation++;
        for (NSMutableDictionary *entry in _animatedEntries)
        {
            [entry removeObjectForKey:@"frames"];
            entry[@"busy"] = @NO;
            ((CALayer *)entry[@"layer"]).contents = nil;
        }
        for (CAEmitterLayer *emitter in _emitters)
            emitter.birthRate = 0;
        for (NSDictionary *entry in _videoEntries)
            [(AVPlayer *)entry[@"player"] pause];
    }
    else
    {
        _sceneRoot.speed = 1;
        _sceneRoot.timeOffset = 0;
        _sceneRoot.beginTime = 0;
        _sceneRoot.beginTime = [_sceneRoot convertTime:CACurrentMediaTime() fromLayer:nil] - _pausedAt;
        for (NSMutableDictionary *entry in _animatedEntries)
            [self prepareAnimation:entry];
        for (CAEmitterLayer *emitter in _emitters)
            emitter.birthRate = 1;
        for (NSDictionary *entry in _videoEntries)
            if ([entry[@"ready"] boolValue])
                [(AVPlayer *)entry[@"player"] play];
    }
}

- (void)refreshVisibility
{
    [self updatePlayback:[self isVisibleInWindow]];
}

- (void)advanceFrames:(CFTimeInterval)delta
{
    _sceneTime += delta;
    [self advanceDynamics];
    [self advanceSpectrum];
    for (NSMutableDictionary *entry in _animatedEntries)
    {
        TGAnimatedStickerFrames *frames = entry[@"frames"];
        NSUInteger count = [entry[@"count"] unsignedIntegerValue];
        if (frames == nil || count <= 1 || [entry[@"busy"] boolValue])
            continue;
        CFTimeInterval elapsed = [entry[@"elapsed"] doubleValue] + delta;
        NSTimeInterval delay = MAX(.02, frames.frameDuration);
        if (elapsed >= delay)
        {
            NSUInteger next = ([entry[@"index"] unsignedIntegerValue] + MIN(4, (NSUInteger)(elapsed / delay))) % count;
            [self requestFrame:entry index:next poster:NO];
            elapsed = fmod(elapsed, delay);
        }
        entry[@"elapsed"] = @(elapsed);
    }
}

- (void)advanceSpectrum
{
    if (_spectrumEntries.count == 0)
        return;
    float bands[16];
    OGPluginMusicSpectrumCopyBands(bands, 16);
    for (NSDictionary *entry in _spectrumEntries)
    {
        CAShapeLayer *layer = entry[@"layer"];
        CGRect rect = [entry[@"frame"] CGRectValue];
        NSUInteger count = MIN(16, MAX(4, [entry[@"bars"] unsignedIntegerValue]));
        CGFloat space = rect.size.width / count;
        CGMutablePathRef path = CGPathCreateMutable();
        for (NSUInteger i = 0; i < count; i++)
        {
            float amplitude = bands[i * 16 / count];
            CGFloat height = MAX(1.0f, amplitude * rect.size.height);
            CGRect bar = CGRectMake(i * space + space * .17f, rect.size.height - height,
                                    space * .66f, height);
            CGPathAddRect(path, NULL, bar);
        }
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        layer.path = path;
        [CATransaction commit];
        CGPathRelease(path);
    }
}

- (void)advanceDynamics
{
    for (NSDictionary *entry in _dynamicEntries)
    {
        NSDictionary *node = entry[@"node"];
        if ([node[@"physics"] isEqualToString:@"frame"])
        {
            NSDictionary *parameters = node[@"frame_params"];
            CALayer *container = entry[@"container"];
            NSArray *sprites = entry[@"sprites"];
            float unitsX = container.bounds.size.width / 256.0f;
            float unitsY = container.bounds.size.height / 256.0f;
            float base = OGSceneNumber(parameters[@"width"], 24) *
                         OGSceneNumber(parameters[@"scale"], 100) / 100.0f;
            float pivot = (OGSceneNumber(parameters[@"orbit"], 0) +
                           OGSceneNumber(parameters[@"at"], 0) * 360.0f) * M_PI / 180.0f;
            float cosine = cosf(pivot);
            float sine = sinf(pivot);
            float shiftX = (OGSceneNumber(parameters[@"x"], .5f) - .5f) * 256.0f;
            float shiftY = (OGSceneNumber(parameters[@"y"], .5f) - .5f) * 256.0f;
            float sourceWidth = OGSceneNumber(entry[@"pixel_width"], 48);
            float sourceHeight = OGSceneNumber(entry[@"pixel_height"], 48);
            float denominator = MAX(sourceWidth, sourceHeight);
            float time = fmodf((float)CACurrentMediaTime(), 3600.0f);
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            for (NSUInteger index = 0; index < sprites.count; index++)
            {
                float x, y, degrees, opacity, scale;
                OGSceneFrameParticle(parameters, index, time, &x, &y, &degrees, &opacity, &scale);
                float dx = x - 128.0f;
                float dy = y - 128.0f;
                CALayer *sprite = sprites[index];
                sprite.position = CGPointMake((128.0f + dx * cosine - dy * sine + shiftX) * unitsX,
                                              (128.0f + dx * sine + dy * cosine + shiftY) * unitsY);
                CGFloat width = MAX(.1f, base * scale * sourceWidth / denominator * unitsX);
                CGFloat height = MAX(.1f, base * scale * sourceHeight / denominator * unitsY);
                sprite.bounds = CGRectMake(0, 0, width, height);
                sprite.transform = CATransform3DMakeRotation(degrees * M_PI / 180.0f + pivot, 0, 0, 1);
                sprite.opacity = opacity;
            }
            [CATransaction commit];
            continue;
        }
        CAEmitterLayer *emitter = entry[@"emitter"];
        CAEmitterCell *cell = [entry[@"cell"] copy];
        CGFloat swirl = OGSceneNumber(node[@"swirl"], 0);
        CGFloat chaos = OGSceneNumber(node[@"chaos"], 0);
        CGFloat scatter = OGSceneNumber(node[@"scatter"], 0);
        CGFloat gravity = OGSceneNumber(node[@"gravity"], 0);
        CGFloat velocity = OGSceneNumber(node[@"velocity"], 25);
        CGFloat spin = OGSceneNumber(node[@"spin"], 0);
        CGFloat scale = OGSceneNumber(node[@"scale"], .4);
        CGFloat birthRate = OGSceneNumber(node[@"birth_rate"], 3);
        for (NSDictionary *animation in node[@"animations"])
        {
            NSString *property = animation[@"property"];
            CGFloat value = OGSceneAnimatedNumber(animation, _sceneTime);
            if ([property isEqualToString:@"swirl"])
                swirl = value;
            else if ([property isEqualToString:@"chaos"])
                chaos = value;
            else if ([property isEqualToString:@"scatter"])
                scatter = value;
            else if ([property isEqualToString:@"gravity"])
                gravity = value;
            else if ([property isEqualToString:@"velocity"])
                velocity = value;
            else if ([property isEqualToString:@"particle_spin"])
                spin = value;
            else if ([property isEqualToString:@"particle_scale"])
                scale = value;
            else if ([property isEqualToString:@"birth_rate"])
                birthRate = value;
        }
        cell.birthRate = birthRate;
        cell.velocity = velocity;
        cell.velocityRange = fabs(velocity) * chaos;
        cell.yAcceleration = gravity;
        cell.scale = scale;
        cell.spin = spin;
        cell.spinRange = fabs(spin) * chaos;
        cell.emissionRange = scatter * M_PI / 180.0f;
        cell.emissionLongitude = (OGSceneNumber(node[@"course"], 0) + sin(_sceneTime * swirl) * scatter) * M_PI / 180.0f;
        if ([node[@"flow"] isEqualToString:@"in"])
            cell.emissionLongitude += M_PI;
        emitter.emitterCells = @[cell];
    }
}

- (void)prepareCaptureAtTime:(CFTimeInterval)time
{
    if (!_sceneActive)
        [self updatePlayback:YES];
    CFTimeInterval elapsed = MAX(0, time);
    [self advanceFrames:MAX(0, elapsed - _sceneTime)];
    [self applyCaptureTimeline:_sceneDescription[@"layers"] layers:_sceneRoot.sublayers time:elapsed];
    _sceneRoot.speed = 0;
    _sceneRoot.timeOffset = elapsed;
}

- (void)applyCaptureTimeline:(NSArray *)nodes layers:(NSArray *)layers time:(CFTimeInterval)time
{
    NSUInteger count = MIN(nodes.count, layers.count);
    for (NSUInteger index = 0; index < count; index++)
    {
        NSDictionary *node = nodes[index];
        CALayer *layer = layers[index];
        CGPoint offset = CGPointZero;
        CGPoint shift = CGPointZero;
        NSDictionary *transform = node[@"transform"];
        if ([transform isKindOfClass:[NSDictionary class]] && layer.sublayers.count > 0)
        {
            layer = layer.sublayers[0];
            CGRect frame = OGSceneRect(node[@"frame"]);
            offset = OGSceneTransformedOrigin(frame, transform);
            shift = CGPointMake(-frame.origin.x, -frame.origin.y);
        }
        CGFloat scale = 1;
        CGFloat angle = 0;
        BOOL transformChanged = NO;
        for (NSDictionary *animation in node[@"animations"])
        {
            NSString *property = animation[@"property"];
            if ([property isEqualToString:@"opacity"])
                layer.opacity = OGSceneAnimatedNumber(animation, time);
            else if ([property isEqualToString:@"position"])
                layer.position = CGPointMake(OGSceneCaptureComponent(animation, time, 0) + offset.x,
                                             OGSceneCaptureComponent(animation, time, 1) + offset.y);
            else if ([property isEqualToString:@"frame"])
            {
                CGRect rect = CGRectMake(OGSceneCaptureComponent(animation, time, 0),
                                         OGSceneCaptureComponent(animation, time, 1),
                                         OGSceneCaptureComponent(animation, time, 2),
                                         OGSceneCaptureComponent(animation, time, 3));
                layer.bounds = CGRectMake(0, 0, rect.size.width, rect.size.height);
                layer.position = CGPointMake(rect.origin.x + shift.x + rect.size.width * layer.anchorPoint.x,
                                             rect.origin.y + shift.y + rect.size.height * layer.anchorPoint.y);
            }
            else if ([property isEqualToString:@"scale"])
            {
                scale = OGSceneAnimatedNumber(animation, time);
                transformChanged = YES;
            }
            else if ([property isEqualToString:@"rotation"])
            {
                angle = OGSceneAnimatedNumber(animation, time);
                transformChanged = YES;
            }
            else if ([property isEqualToString:@"stroke_width"] && [layer isKindOfClass:[CAShapeLayer class]])
                ((CAShapeLayer *)layer).lineWidth = OGSceneAnimatedNumber(animation, time);
            else if ([property isEqualToString:@"corner_radius"] && [layer isKindOfClass:[CAShapeLayer class]])
            {
                CGPathRef path = OGScenePath(@{ @"shape": @"roundrect", @"corner_radius": @(OGSceneAnimatedNumber(animation, time)) }, layer.bounds);
                ((CAShapeLayer *)layer).path = path;
                CGPathRelease(path);
            }
        }
        if (transformChanged)
            layer.affineTransform = CGAffineTransformScale(CGAffineTransformMakeRotation(angle), scale, scale);
        if ([node[@"kind"] isEqualToString:@"group"])
            [self applyCaptureTimeline:node[@"children"] layers:layer.sublayers time:time];
    }
}

- (BOOL)captureReady
{
    if (_pendingCaptureImages != 0 || _captureFailed)
        return NO;
    for (NSDictionary *entry in _animatedEntries)
        if ([entry[@"busy"] boolValue] || ((CALayer *)entry[@"layer"]).contents == nil)
            return NO;
    return YES;
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (self.window != nil && _needsPlayback)
        [[OGPluginSceneTicker shared] addScene:self];
    else
        [[OGPluginSceneTicker shared] removeScene:self];
    if (self.window == nil)
        [self updatePlayback:NO];
}

- (void)stop
{
    _generation++;
    [self updatePlayback:NO];
    [[OGPluginSceneTicker shared] removeScene:self];
    [_animatedEntries removeAllObjects];
    [_dynamicEntries removeAllObjects];
    [self removeFromSuperview];
}

@end

#endif
