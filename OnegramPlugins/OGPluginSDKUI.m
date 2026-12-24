#import "OGPluginUI.h"
#import "OGPluginProfile.h"
#import "OGPluginSceneView.h"
#import "../Telegraph/TGModernTextViewModel.h"
#import "../Telegraph/TGPresentation.h"
#import "../Telegraph/TGTextMessageBackgroundViewModel.h"
#import <CoreText/CoreText.h>
#import <math.h>
#import <sys/sysctl.h>

extern void OGPluginCellMetricsRecord(unsigned int kind, double elapsedMilliseconds);

#if OG_PLUGINS_AVAILABLE

#import "OGPlugins.h"

#import "../legacy/TelegraphKit/TGDialogListCell.h"
#import "../Telegraph/TGModernConversationTitleView.h"
#import <objc/message.h>
#import <objc/runtime.h>

static char OGSDKMessageViewKey;
static char OGSDKDialogViewKey;
static char OGSDKDialogNameKey;
static char OGSDKProfileViewKey;
static char OGSDKInputKey;
static NSMutableDictionary *OGSDKPlayerThemes;
static NSUInteger OGSDKNameAnimations;
static NSMutableDictionary *OGSDKLoadedFonts;
static NSMutableDictionary *OGSDKFontWaiters;
static NSCache *OGSDKBadgeCache;

static UIColor *OGSDKColor(NSString *value)
{
    if (![value isKindOfClass:[NSString class]] || value.length != 7 || ![value hasPrefix:@"#"])
        return nil;
    NSScanner *scanner = [NSScanner scannerWithString:[value substringFromIndex:1]];
    unsigned int components = 0;
    if (![scanner scanHexInt:&components] || !scanner.isAtEnd)
        return nil;
    return [UIColor colorWithRed:((components >> 16) & 255) / 255.0f green:((components >> 8) & 255) / 255.0f blue:(components & 255) / 255.0f alpha:1.0f];
}

static UIView *OGSDKMessageContent(UIView *cell)
{
    SEL selector = NSSelectorFromString(@"contentViewForBinding");
    if ([cell respondsToSelector:selector])
        return ((UIView *(*)(id, SEL))objc_msgSend)(cell, selector);
    return nil;
}

@interface OGSDKDecorationViews : NSObject

@property (nonatomic, strong) UIView *container;
@property (nonatomic, strong) UIView *backdrop;
@property (nonatomic, strong) UILabel *badge;
@property (nonatomic, strong) UILabel *signature;
@property (nonatomic, strong) UIView *avatarFrame;
@property (nonatomic, strong) UIView *nameEmoji;
@property (nonatomic, weak) UIView *avatarTarget;
@property (nonatomic, strong) CALayer *previousAvatarMask;
@property (nonatomic, strong) CAShapeLayer *avatarMask;
@property (nonatomic) CGRect avatarMaskBounds;
@property (nonatomic) CGRect avatarRingGeometry;
@property (nonatomic, strong) CAShapeLayer *avatarRing;
@property (nonatomic, copy) NSDictionary *avatarShape;
@property (nonatomic, strong) UIView *badgeImage;
@property (nonatomic, strong) UIControl *tagControl;
@property (nonatomic, strong) id tagTarget;
@property (nonatomic, strong) UIView *nameEffect;
@property (nonatomic, strong) NSMutableArray *animatedLayers;
@property (nonatomic, strong) NSMutableArray *layerRestores;
@property (nonatomic, copy) NSDictionary *state;
@property (nonatomic) CGFloat baseAlpha;
@property (nonatomic) bool baseHidden;
@property (nonatomic, strong) NSMutableArray *restores;
@property (nonatomic, strong) NSMutableArray *overlays;
@property (nonatomic, strong) NSMutableArray *gradientLayers;

@end

@implementation OGSDKDecorationViews
@end

static UILabel *OGSDKLabel(UIView *container, CGFloat size)
{
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.backgroundColor = [UIColor clearColor];
    label.font = [UIFont systemFontOfSize:size];
    label.textColor = [UIColor darkGrayColor];
    label.userInteractionEnabled = false;
    label.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [container addSubview:label];
    return label;
}

static void OGSDKRemoveViews(id object, const void *key)
{
    OGSDKDecorationViews *views = objc_getAssociatedObject(object, key);
    if (views == nil)
        return;
    if (views.avatarTarget != nil)
        views.avatarTarget.layer.mask = views.previousAvatarMask;
    [views.avatarRing removeFromSuperlayer];
    for (NSDictionary *saved in views.layerRestores)
    {
        CALayer *layer = saved[@"layer"];
        if (layer != nil)
        {
            id shadow = saved[@"color"];
            layer.shadowColor = shadow == [NSNull null] ? NULL : (__bridge CGColorRef)shadow;
            layer.shadowOpacity = [saved[@"opacity"] floatValue];
            layer.shadowRadius = [saved[@"radius"] floatValue];
            NSValue *offset = saved[@"offset"];
            if ([offset isKindOfClass:[NSValue class]])
                layer.shadowOffset = offset.CGSizeValue;
        }
    }
    if (views.animatedLayers.count <= OGSDKNameAnimations)
        OGSDKNameAnimations -= views.animatedLayers.count;
    else
        OGSDKNameAnimations = 0;
    for (UIView *overlay in views.overlays)
    {
        if ([overlay isKindOfClass:[OGPluginSceneView class]])
            [(OGPluginSceneView *)overlay stop];
        [overlay removeFromSuperview];
    }
    for (CALayer *layer in views.gradientLayers)
        [layer removeFromSuperlayer];
    [views.backdrop removeFromSuperview];
    [views.badgeImage removeFromSuperview];
    [views.container removeFromSuperview];
    objc_setAssociatedObject(object, key, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static NSArray *OGSDKGradientColors(id values)
{
    if (![values isKindOfClass:[NSArray class]])
        return nil;
    NSArray *items = values;
    if (items.count < 2)
        return nil;
    NSMutableArray *colors = [[NSMutableArray alloc] initWithCapacity:items.count];
    for (id value in items)
    {
        UIColor *color = OGSDKColor(value);
        if (color == nil)
            return nil;
        [colors addObject:color];
    }
    return colors;
}

static UIView *OGSDKMediaView(id value, CGSize size)
{
    NSDictionary *scene = nil;
    NSString *path = nil;
    if ([value isKindOfClass:[NSDictionary class]])
    {
        if ([value[@"size"] isKindOfClass:[NSArray class]] && [value[@"layers"] isKindOfClass:[NSArray class]])
            scene = value;
        else if ([value[@"scene"] isKindOfClass:[NSDictionary class]])
            scene = value[@"scene"];
        else
            path = value[@"image"];
    }
    else if ([value isKindOfClass:[NSString class]])
        path = value;
    if (scene == nil && [path isKindOfClass:[NSString class]] && path.length != 0)
    {
        NSString *format = [[path pathExtension] lowercaseString];
        if ([format isEqualToString:@"webp"])
        {
            NSString *resolved = OGPythonAuditReadablePath(path);
            if (resolved == nil)
                return nil;
            NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:resolved error:NULL];
            if (attributes == nil || [attributes fileSize] > 4 * 1024 * 1024)
                return nil;
            UIImageView *imageView = [[UIImageView alloc] initWithFrame:CGRectZero];
            imageView.contentMode = UIViewContentModeScaleAspectFit;
            imageView.userInteractionEnabled = NO;
            __weak UIImageView *weakView = imageView;
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
                SEL selector = NSSelectorFromString(@"convertFromWebP:compressedData:error:");
                UIImage *image = [[UIImage class] respondsToSelector:selector] ? ((id (*)(id, SEL, id, id, id))objc_msgSend)([UIImage class], selector, resolved, nil, nil) : nil;
                if (image != nil && MAX(image.size.width, image.size.height) > 128.0f)
                {
                    CGFloat scale = 128.0f / MAX(image.size.width, image.size.height);
                    CGSize target = CGSizeMake(image.size.width * scale, image.size.height * scale);
                    UIGraphicsBeginImageContextWithOptions(target, NO, 1.0f);
                    [image drawInRect:CGRectMake(0, 0, target.width, target.height)];
                    image = UIGraphicsGetImageFromCurrentImageContext();
                    UIGraphicsEndImageContext();
                }
                dispatch_async(dispatch_get_main_queue(), ^{ weakView.image = image; });
            });
            return imageView;
        }
        if (![format isEqualToString:@"png"] && ![format isEqualToString:@"jpg"] && ![format isEqualToString:@"jpeg"] && ![format isEqualToString:@"tgs"] && ![format isEqualToString:@"webm"])
            return nil;
        scene = @{ @"size": @[ @(size.width), @(size.height) ],
                   @"layers": @[ @{ @"kind": @"image", @"frame": @[ @0, @0, @(size.width), @(size.height) ],
                                    @"path": path, @"format": format, @"fit": @"contain" } ] };
    }
    UIView *view = scene != nil ? [OGPluginSceneView viewWithDescription:scene] : nil;
    if (view != nil)
        view.userInteractionEnabled = NO;
    return view;
}

static UIView *OGSDKEmojiView(id value)
{
    if (![value isKindOfClass:[NSDictionary class]])
        return nil;
    NSString *path = value[@"path"];
    if (![path isKindOfClass:[NSString class]])
        return nil;
    UIView *view = OGSDKMediaView(path, CGSizeMake(32.0f, 32.0f));
    view.contentMode = UIViewContentModeScaleAspectFit;
    return view;
}

static UIBezierPath *OGSDKAvatarPath(CGRect bounds, NSDictionary *shape)
{
    NSString *kind = [shape[@"kind"] isKindOfClass:[NSString class]] ? shape[@"kind"] : @"circle";
    CGFloat side = MIN(bounds.size.width, bounds.size.height);
    CGRect rect = CGRectMake(CGRectGetMidX(bounds) - side / 2.0f, CGRectGetMidY(bounds) - side / 2.0f, side, side);
    if ([kind isEqualToString:@"circle"])
        return [UIBezierPath bezierPathWithOvalInRect:rect];
    if ([kind isEqualToString:@"rounded"])
        return [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:side * MAX(0.0f, MIN(.5f, [shape[@"radius"] floatValue]))];
    UIBezierPath *path = [UIBezierPath bezierPath];
    NSArray *points = [shape[@"points"] isKindOfClass:[NSArray class]] ? shape[@"points"] : nil;
    if ([kind isEqualToString:@"polygon"] && points.count >= 3)
    {
        BOOL started = NO;
        for (NSArray *point in points)
        {
            if (![point isKindOfClass:[NSArray class]] || point.count != 2)
                return nil;
            CGPoint position = CGPointMake(CGRectGetMinX(rect) + [point[0] floatValue] * side,
                                           CGRectGetMinY(rect) + [point[1] floatValue] * side);
            if (!started)
                [path moveToPoint:position];
            else
                [path addLineToPoint:position];
            started = YES;
        }
    }
    else if ([kind isEqualToString:@"hexagon"] || [kind isEqualToString:@"star"])
    {
        BOOL star = [kind isEqualToString:@"star"];
        NSUInteger vertices = star ? 10 : 6;
        for (NSUInteger index = 0; index < vertices; index++)
        {
            CGFloat angle = (CGFloat)index * 2.0f * (CGFloat)M_PI / vertices - (CGFloat)M_PI / 2.0f;
            CGFloat radius = side * (star && index % 2 != 0 ? .23f : .49f);
            CGPoint position = CGPointMake(CGRectGetMidX(rect) + cosf(angle) * radius,
                                           CGRectGetMidY(rect) + sinf(angle) * radius);
            if (index == 0)
                [path moveToPoint:position];
            else
                [path addLineToPoint:position];
        }
    }
    else
        return nil;
    [path closePath];
    return path;
}

static BOOL OGSDKAnimationsAllowed(void)
{
    uint64_t memory = 0;
    size_t size = sizeof(memory);
    if (sysctlbyname("hw.memsize", &memory, &size, NULL, 0) != 0 || memory == 0)
        memory = 512ULL * 1048576ULL;
    return OGSDKNameAnimations < (memory <= 512ULL * 1048576ULL ? 4 : 12);
}

static void OGSDKUpdateAvatar(OGSDKDecorationViews *views, CGRect geometry)
{
    if (views.avatarTarget == nil)
        return;
    CGRect bounds = views.avatarTarget.bounds;
    bool maskIsCurrent = views.avatarMask != nil && views.avatarTarget.layer.mask == views.avatarMask && CGRectEqualToRect(views.avatarMaskBounds, bounds);
    if (!maskIsCurrent)
    {
        UIBezierPath *shape = OGSDKAvatarPath(bounds, views.avatarShape);
        if (shape == nil)
            return;
        if (views.avatarShape != nil)
        {
            CAShapeLayer *mask = [CAShapeLayer layer];
            mask.frame = bounds;
            mask.path = shape.CGPath;
            views.avatarTarget.layer.mask = mask;
            views.avatarMask = mask;
            views.avatarMaskBounds = bounds;
        }
    }
    NSDictionary *ring = [views.state[@"avatar_ring"] isKindOfClass:[NSDictionary class]] ? views.state[@"avatar_ring"] : nil;
    if (ring != nil)
    {
        if (views.avatarRing == nil)
        {
            views.avatarRing = [CAShapeLayer layer];
            views.avatarRing.fillColor = [UIColor clearColor].CGColor;
            views.avatarRing.contentsScale = [UIScreen mainScreen].scale;
            [views.container.layer addSublayer:views.avatarRing];
        }
        if (views.avatarRing.path == NULL || !CGRectEqualToRect(views.avatarRingGeometry, geometry))
        {
            views.avatarRing.frame = geometry;
            views.avatarRing.path = OGSDKAvatarPath(CGRectMake(0, 0, geometry.size.width, geometry.size.height), views.avatarShape).CGPath;
            views.avatarRingGeometry = geometry;
        }
        views.avatarRing.strokeColor = OGSDKColor(ring[@"color"]).CGColor;
        views.avatarRing.lineWidth = MAX(.5f, MIN(6.0f, [ring[@"width"] floatValue]));
        views.avatarRing.opacity = MAX(0.0f, MIN(1.0f, [ring[@"opacity"] floatValue]));
        if ([ring[@"pulse"] boolValue] && OGSDKAnimationsAllowed() && views.avatarRing.animationKeys.count == 0)
        {
            CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"opacity"];
            animation.fromValue = @(views.avatarRing.opacity * .55f);
            animation.toValue = @(views.avatarRing.opacity);
            animation.duration = 1.6f;
            animation.autoreverses = YES;
            animation.repeatCount = HUGE_VALF;
            [views.avatarRing addAnimation:animation forKey:@"cpbRingPulse"];
            if (views.animatedLayers == nil)
                views.animatedLayers = [[NSMutableArray alloc] init];
            [views.animatedLayers addObject:views.avatarRing];
            OGSDKNameAnimations++;
        }
    }
}

static void OGSDKAttachAvatar(OGSDKDecorationViews *views, UIView *avatar, CGRect geometry)
{
    if (views == nil || avatar == nil)
        return;
    NSDictionary *shape = [views.state[@"avatar_shape"] isKindOfClass:[NSDictionary class]] ? views.state[@"avatar_shape"] : nil;
    NSDictionary *ring = [views.state[@"avatar_ring"] isKindOfClass:[NSDictionary class]] ? views.state[@"avatar_ring"] : nil;
    if (shape == nil && ring == nil)
        return;
    views.avatarTarget = avatar;
    views.previousAvatarMask = avatar.layer.mask;
    views.avatarShape = shape;
    views.avatarMask = nil;
    views.avatarRingGeometry = CGRectNull;
    OGSDKUpdateAvatar(views, geometry);
}

static void OGSDKBadgeCrop(UIImageView *view, NSDictionary *badge)
{
    if (view.image == nil || view.bounds.size.width <= 0 || view.bounds.size.height <= 0)
        return;
    CGFloat imageAspect = view.image.size.width / MAX(1.0f, view.image.size.height);
    CGFloat viewAspect = view.bounds.size.width / view.bounds.size.height;
    CGFloat focusX = MAX(0.0f, MIN(1.0f, [badge[@"x"] floatValue]));
    CGFloat focusY = MAX(0.0f, MIN(1.0f, [badge[@"y"] floatValue]));
    CGRect crop = CGRectMake(0, 0, 1, 1);
    if (imageAspect > viewAspect)
    {
        crop.size.width = viewAspect / imageAspect;
        crop.origin.x = (1.0f - crop.size.width) * focusX;
    }
    else
    {
        crop.size.height = imageAspect / viewAspect;
        crop.origin.y = (1.0f - crop.size.height) * focusY;
    }
    view.layer.contentsRect = crop;
}

static UIView *OGSDKBadge(OGSDKDecorationViews *views, CGRect avatar, BOOL dialog)
{
    NSDictionary *badge = [views.state[@"badge_image"] isKindOfClass:[NSDictionary class]] ? views.state[@"badge_image"] : nil;
    if (badge == nil)
        return nil;
    NSString *path = OGPythonAuditReadablePath(badge[@"path"]);
    if (path.length == 0)
        return nil;
    UIView *parent = dialog ? views.container.superview : views.container;
    CGFloat width = MAX(12.0f, MIN(100.0f, [badge[@"width"] floatValue]));
    CGFloat side = dialog ? width : MAX(12.0f, MIN(avatar.size.width, avatar.size.width * width / 100.0f));
    CGRect area = dialog ? CGRectMake(MAX(0.0f, parent.bounds.size.width * (1.0f - width / 100.0f)), 0,
                                      MIN(parent.bounds.size.width, parent.bounds.size.width * width / 100.0f),
                                      parent.bounds.size.height) :
                           CGRectMake(CGRectGetMaxX(avatar) - side, CGRectGetMaxY(avatar) - side, side, side);
    UIImageView *image = [[UIImageView alloc] initWithFrame:area];
    image.userInteractionEnabled = NO;
    image.contentMode = UIViewContentModeScaleToFill;
    image.clipsToBounds = YES;
    if (dialog)
        image.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleHeight;
    image.alpha = MAX(0.0f, MIN(1.0f, [badge[@"alpha"] floatValue]));
    CGFloat fade = MAX(.15f, MIN(1.0f, [badge[@"fade"] floatValue]));
    if (dialog)
    {
        CAGradientLayer *mask = [CAGradientLayer layer];
        mask.frame = image.bounds;
        mask.colors = @[(id)[UIColor clearColor].CGColor, (id)[UIColor whiteColor].CGColor];
        mask.locations = @[@0, @(fade)];
        mask.startPoint = CGPointMake(0, .5f);
        mask.endPoint = CGPointMake(1, .5f);
        image.layer.mask = mask;
    }
    if (dialog)
        [parent insertSubview:image atIndex:0];
    else
        [parent addSubview:image];
    views.badgeImage = image;
    if (OGSDKBadgeCache == nil)
    {
        OGSDKBadgeCache = [[NSCache alloc] init];
        OGSDKBadgeCache.totalCostLimit = 4 * 1048576;
        OGSDKBadgeCache.countLimit = 16;
    }
    UIImage *cached = [OGSDKBadgeCache objectForKey:path];
    if (cached != nil)
    {
        image.image = cached;
        OGSDKBadgeCrop(image, badge);
    }
    else
    {
        __weak UIImageView *weakImage = image;
        NSDictionary *options = [badge copy];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
            UIImage *loaded = [UIImage imageWithContentsOfFile:path];
            if (loaded == nil && [[[path pathExtension] lowercaseString] isEqualToString:@"webp"])
            {
                SEL selector = NSSelectorFromString(@"convertFromWebP:compressedData:error:");
                if ([[UIImage class] respondsToSelector:selector])
                    loaded = ((id (*)(id, SEL, id, id, id))objc_msgSend)([UIImage class], selector, path, nil, nil);
            }
            if (loaded != nil)
            {
                CGFloat scale = MIN(1.0f, 512.0f / MAX(loaded.size.width, loaded.size.height));
                if (scale < 1.0f)
                {
                    CGSize target = CGSizeMake(MAX(1.0f, floorf(loaded.size.width * scale)),
                                               MAX(1.0f, floorf(loaded.size.height * scale)));
                    UIGraphicsBeginImageContextWithOptions(target, NO, 1.0f);
                    [loaded drawInRect:CGRectMake(0, 0, target.width, target.height)];
                    loaded = UIGraphicsGetImageFromCurrentImageContext();
                    UIGraphicsEndImageContext();
                }
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                if (loaded != nil)
                    [OGSDKBadgeCache setObject:loaded forKey:path cost:(NSUInteger)(loaded.size.width * loaded.size.height * 4)];
                UIImageView *target = weakImage;
                if (target.superview != nil)
                {
                    target.image = loaded;
                    OGSDKBadgeCrop(target, options);
                }
            });
        });
    }
    return image;
}

@interface OGSDKChatTagTarget : NSObject
@property (nonatomic, weak) UIView *cell;
@property (nonatomic, weak) UIViewController *controller;
@property (nonatomic, copy) NSDictionary *tag;
@property (nonatomic, strong) NSNumber *generation;
@property (nonatomic) int32_t messageId;
@property (nonatomic) BOOL dialog;
- (void)pressed:(id)sender;
@end

@implementation OGSDKChatTagTarget
- (void)pressed:(id)sender
{
    UIView *cell = self.cell;
    if (cell == nil)
        return;
    BOOL valid = self.dialog ? [OGPluginUIBridge validateDialogCell:cell generation:self.generation] :
        [OGPluginUIBridge validateMessageCell:cell controller:self.controller generation:self.generation messageId:self.messageId];
    if (valid)
        OGPluginUIChatTagPressed(self.tag);
}
@end

static void OGSDKAttachTag(OGSDKDecorationViews *views, UIView *cell, UIViewController *controller, UIView *parent, BOOL dialog)
{
    NSDictionary *tag = [views.state[@"clan_tag"] isKindOfClass:[NSDictionary class]] ? views.state[@"clan_tag"] : nil;
    NSString *text = [tag[@"text"] isKindOfClass:[NSString class]] ? tag[@"text"] : nil;
    if (text.length == 0 || text.length > 32 || parent == nil)
        return;
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    UIColor *tint = OGSDKColor(tag[@"color"]);
    if (tint == nil)
        tint = [UIColor orangeColor];
    button.backgroundColor = [tint colorWithAlphaComponent:.18f];
    button.layer.cornerRadius = 8.0f;
    button.layer.borderWidth = .75f;
    button.layer.borderColor = tint.CGColor;
    button.titleLabel.font = [UIFont boldSystemFontOfSize:10.0f];
    [button setTitle:text forState:UIControlStateNormal];
    [button setTitleColor:tint forState:UIControlStateNormal];
    [button sizeToFit];
    NSString *emojiPath = [tag[@"emoji_image"] isKindOfClass:[NSString class]] ? tag[@"emoji_image"] : nil;
    UIView *emoji = emojiPath.length != 0 ? OGSDKMediaView(emojiPath, CGSizeMake(13.0f, 13.0f)) : nil;
    button.bounds = CGRectMake(0, 0, MIN(180.0f, MAX(42.0f, button.bounds.size.width + (emoji != nil ? 31.0f : 14.0f))), 18.0f);
    if (emoji != nil)
    {
        emoji.frame = CGRectMake(5.0f, 2.5f, 13.0f, 13.0f);
        [button addSubview:emoji];
        button.titleEdgeInsets = UIEdgeInsetsMake(0, 16.0f, 0, 0);
        if (views.overlays == nil)
            views.overlays = [[NSMutableArray alloc] init];
        [views.overlays addObject:emoji];
    }
    button.accessibilityLabel = [NSString stringWithFormat:@"%@, %ld", text, (long)[tag[@"rank"] integerValue]];
    OGSDKChatTagTarget *target = [[OGSDKChatTagTarget alloc] init];
    target.cell = cell;
    target.controller = controller;
    target.tag = tag;
    target.dialog = dialog;
    target.generation = views.state[@"sdk_generation"];
    target.messageId = [views.state[@"message_id"] intValue];
    [button addTarget:target action:@selector(pressed:) forControlEvents:UIControlEventTouchUpInside];
    [parent addSubview:button];
    views.tagControl = button;
    views.tagTarget = target;
    if (views.overlays == nil)
        views.overlays = [[NSMutableArray alloc] init];
    [views.overlays addObject:button];
}

static void OGSDKApplyNameShadow(OGSDKDecorationViews *views, UIView *target, NSDictionary *effect)
{
    if (target == nil || ![effect isKindOfClass:[NSDictionary class]])
        return;
    CALayer *layer = target.layer;
    if (views.layerRestores == nil)
        views.layerRestores = [[NSMutableArray alloc] init];
    [views.layerRestores addObject:@{ @"layer": layer,
                                      @"color": layer.shadowColor != NULL ? (__bridge id)layer.shadowColor : [NSNull null],
                                      @"opacity": @(layer.shadowOpacity),
                                      @"radius": @(layer.shadowRadius),
                                      @"offset": [NSValue valueWithCGSize:layer.shadowOffset] }];
    layer.shadowColor = OGSDKColor(effect[@"color"]).CGColor;
    layer.shadowOpacity = MAX(0.0f, MIN(1.0f, [effect[@"opacity"] floatValue]));
    layer.shadowRadius = MIN(12.0f, [effect[@"radius"] floatValue]);
    layer.shadowOffset = CGSizeMake([effect[@"dx"] floatValue], [effect[@"dy"] floatValue]);
}

static void OGSDKApplySecondaryNameShadow(OGSDKDecorationViews *views, UIView *target, NSString *name,
                                          CFTypeRef font, CGFloat size, UIColor *color, NSDictionary *effect)
{
    if (target == nil || name.length == 0 || font == NULL || ![effect isKindOfClass:[NSDictionary class]])
        return;
    UIColor *shadowColor = OGSDKColor(effect[@"color"]);
    if (shadowColor == nil)
        return;
    CATextLayer *layer = [CATextLayer layer];
    layer.frame = target.bounds;
    layer.contentsScale = [UIScreen mainScreen].scale;
    layer.string = name;
    layer.font = font;
    layer.fontSize = size;
    layer.truncationMode = kCATruncationEnd;
    layer.foregroundColor = (color ?: [UIColor blackColor]).CGColor;
    layer.shadowColor = shadowColor.CGColor;
    layer.shadowOpacity = MAX(0.0f, MIN(1.0f, [effect[@"opacity"] floatValue]));
    layer.shadowRadius = MAX(0.0f, MIN(12.0f, [effect[@"radius"] floatValue]));
    layer.shadowOffset = CGSizeMake([effect[@"dx"] floatValue], [effect[@"dy"] floatValue]);
    [target.layer addSublayer:layer];
    if (views.gradientLayers == nil)
        views.gradientLayers = [[NSMutableArray alloc] init];
    [views.gradientLayers addObject:layer];
}

static void OGSDKApplyNameEffect(OGSDKDecorationViews *views, UIView *target, CGRect frame, NSString *text,
                                 CFTypeRef font, CGFloat size, NSDictionary *effect)
{
    if (target == nil || CGRectIsEmpty(frame) || text.length == 0 || font == NULL || effect == nil || !OGSDKAnimationsAllowed())
        return;
    NSArray *colors = OGSDKGradientColors(effect[@"colors"]);
    if (colors.count < 2)
        return;
    NSMutableArray *gradientColors = [[NSMutableArray alloc] initWithCapacity:colors.count];
    for (UIColor *color in colors)
        [gradientColors addObject:(id)color.CGColor];
    CAGradientLayer *gradient = [CAGradientLayer layer];
    gradient.frame = frame;
    gradient.colors = gradientColors;
    CGFloat angle = MAX(0.0f, MIN(360.0f, [effect[@"angle"] floatValue])) * (CGFloat)M_PI / 180.0f;
    CGFloat dx = cosf(angle) * .5f;
    CGFloat dy = sinf(angle) * .5f;
    gradient.startPoint = CGPointMake(.5f - dx, .5f - dy);
    gradient.endPoint = CGPointMake(.5f + dx, .5f + dy);
    CATextLayer *mask = [CATextLayer layer];
    mask.frame = CGRectMake(0, 0, frame.size.width, frame.size.height);
    mask.contentsScale = [UIScreen mainScreen].scale;
    mask.string = text;
    mask.font = font;
    mask.fontSize = size;
    mask.truncationMode = kCATruncationEnd;
    mask.foregroundColor = [UIColor whiteColor].CGColor;
    gradient.mask = mask;
    NSString *mode = effect[@"mode"];
    NSInteger kind = [effect[@"kind"] respondsToSelector:@selector(integerValue)] ? [effect[@"kind"] integerValue] : 0;
    if (kind == 0)
        kind = [mode isEqualToString:@"pulse"] ? 1 : [mode isEqualToString:@"rainbow"] ? 4 : 2;
    if (kind == 2 && gradientColors.count == 2)
    {
        [gradientColors addObject:gradientColors[0]];
        gradient.colors = gradientColors;
    }
    CFTimeInterval duration = MAX(.6, MIN(30.0, [effect[@"duration"] doubleValue]));
    CAAnimation *animation = nil;
    if (kind == 1)
    {
        CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fade.fromValue = @(0.55f);
        fade.toValue = @(1.0f);
        fade.autoreverses = YES;
        animation = fade;
    }
    else if (kind == 2 || kind == 4 || kind == 6 || kind == 7)
    {
        NSMutableArray *rotated = [gradientColors mutableCopy];
        id first = rotated[0];
        [rotated removeObjectAtIndex:0];
        [rotated addObject:first];
        CAKeyframeAnimation *cycle = [CAKeyframeAnimation animationWithKeyPath:@"colors"];
        cycle.values = @[gradientColors, rotated, gradientColors];
        cycle.keyTimes = @[@0, @0.5, @1];
        animation = cycle;
        if (kind == 6 || kind == 7)
        {
            gradient.shadowColor = (kind == 6 ? [UIColor orangeColor] : [UIColor cyanColor]).CGColor;
            gradient.shadowOpacity = .7f;
            gradient.shadowRadius = kind == 6 ? 5.0f : 3.0f;
            gradient.shadowOffset = CGSizeZero;
        }
    }
    else if (kind == 3)
    {
        if (gradientColors.count == 5)
            gradient.locations = @[@0, @0.01, @0.03, @0.05, @0.07];
        CAKeyframeAnimation *glint = [CAKeyframeAnimation animationWithKeyPath:@"locations"];
        glint.values = @[@[@0, @0.01, @0.03, @0.05, @0.07],
                         @[@0.3, @0.38, @0.5, @0.62, @0.7],
                         @[@0.93, @0.95, @0.97, @0.99, @1]];
        animation = glint;
    }
    else if (kind == 5)
    {
        CAKeyframeAnimation *lightning = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
        lightning.values = @[@1, @0.4, @1, @0.7, @1, @0.3, @1];
        lightning.keyTimes = @[@0, @0.08, @0.12, @0.18, @0.22, @0.3, @1];
        gradient.shadowColor = [UIColor whiteColor].CGColor;
        gradient.shadowOpacity = .8f;
        gradient.shadowRadius = 5.0f;
        gradient.shadowOffset = CGSizeZero;
        animation = lightning;
    }
    if (animation == nil)
        return;
    animation.duration = duration;
    animation.repeatCount = HUGE_VALF;
    [gradient addAnimation:animation forKey:@"cpbNameEffect"];
    [target.layer addSublayer:gradient];
    if (views.gradientLayers == nil)
        views.gradientLayers = [[NSMutableArray alloc] init];
    [views.gradientLayers addObject:gradient];
    if (views.animatedLayers == nil)
        views.animatedLayers = [[NSMutableArray alloc] init];
    [views.animatedLayers addObject:gradient];
    OGSDKNameAnimations++;
}

static UIFont *OGSDKChatFont(NSDictionary *value, dispatch_block_t ready)
{
    if (![value isKindOfClass:[NSDictionary class]])
        return nil;
    NSNumber *preset = [value[@"preset"] isKindOfClass:[NSNumber class]] ? value[@"preset"] : nil;
    if (preset != nil)
    {
        NSInteger index = [preset integerValue];
        if (index < 1 || index > 5)
            return nil;
        CGFloat size = MAX(9.0f, MIN(32.0f, [value[@"size"] floatValue]));
        NSArray *families = @[@"Helvetica", @"Georgia-Bold", @"Courier-Bold", @"Helvetica-BoldOblique", @"HelveticaNeue-CondensedBold"];
        UIFont *font = [UIFont fontWithName:families[index - 1] size:size];
        return font ?: [UIFont systemFontOfSize:size];
    }
    NSString *path = value[@"path"];
    if (![path isKindOfClass:[NSString class]] || ![@[@"ttf", @"otf"] containsObject:[[path pathExtension] lowercaseString]])
        return nil;
    NSString *resolved = OGPythonAuditReadablePath(path);
    if (resolved == nil)
        return nil;
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:resolved error:NULL];
    if (attributes == nil || [attributes fileSize] == 0 || [attributes fileSize] > 2 * 1048576)
        return nil;
    if (OGSDKLoadedFonts == nil)
    {
        OGSDKLoadedFonts = [[NSMutableDictionary alloc] init];
        OGSDKFontWaiters = [[NSMutableDictionary alloc] init];
    }
    id cached = OGSDKLoadedFonts[resolved];
    CGFloat size = MAX(9, MIN(32, [value[@"size"] floatValue]));
    if (cached != nil)
        return [cached isKindOfClass:[NSString class]] ? [UIFont fontWithName:cached size:size] : nil;
    NSMutableArray *waiters = OGSDKFontWaiters[resolved];
    if (waiters != nil)
    {
        if (ready != nil && waiters.count < 32)
            [waiters addObject:[ready copy]];
        return nil;
    }
    waiters = [[NSMutableArray alloc] init];
    if (ready != nil)
        [waiters addObject:[ready copy]];
    OGSDKFontWaiters[resolved] = waiters;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        NSString *fontName = nil;
        CGDataProviderRef provider = CGDataProviderCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:resolved]);
        CGFontRef font = provider != NULL ? CGFontCreateWithDataProvider(provider) : NULL;
        if (font != NULL)
        {
            CFErrorRef error = NULL;
            CTFontManagerRegisterGraphicsFont(font, &error);
            if (error != NULL)
                CFRelease(error);
            CFStringRef postScript = CGFontCopyPostScriptName(font);
            if (postScript != NULL)
                fontName = CFBridgingRelease(postScript);
            CGFontRelease(font);
        }
        if (provider != NULL)
            CGDataProviderRelease(provider);
        dispatch_async(dispatch_get_main_queue(), ^{
            NSArray *callbacks = [OGSDKFontWaiters[resolved] copy];
            [OGSDKFontWaiters removeObjectForKey:resolved];
            OGSDKLoadedFonts[resolved] = fontName ?: [NSNull null];
            for (dispatch_block_t callback in callbacks)
                callback();
        });
    });
    return nil;
}

static void OGSDKLayoutDialog(UIView *cell)
{
    OGSDKDecorationViews *views = objc_getAssociatedObject(cell, &OGSDKDialogViewKey);
    if (views == nil || ![cell isKindOfClass:[TGDialogListCell class]])
        return;
    TGDialogListCell *dialog = (TGDialogListCell *)cell;
    CGRect avatar = [dialog pluginDecorationAvatarRect];
    CGRect title = [dialog pluginDecorationNameRect];
    if (views.avatarFrame != nil)
        views.avatarFrame.frame = CGRectInset(avatar, -4.0f, -4.0f);
    if (views.nameEmoji != nil)
        views.nameEmoji.frame = CGRectMake(CGRectGetMaxX(title) + 3.0f, CGRectGetMidY(title) - 9.0f, 18.0f, 18.0f);
    if (views.avatarTarget != nil)
        OGSDKUpdateAvatar(views, avatar);
    NSDictionary *badge = [views.state[@"badge_image"] isKindOfClass:[NSDictionary class]] ? views.state[@"badge_image"] : nil;
    if (views.badgeImage != nil && badge != nil)
    {
        UIView *parent = views.badgeImage.superview;
        CGFloat width = MAX(12.0f, MIN(100.0f, [badge[@"width"] floatValue]));
        CGFloat side = MIN(parent.bounds.size.width, parent.bounds.size.width * width / 100.0f);
        views.badgeImage.frame = CGRectMake(MAX(0.0f, parent.bounds.size.width - side), 0,
                                            side, parent.bounds.size.height);
        views.badgeImage.layer.mask.frame = views.badgeImage.bounds;
        if ([views.badgeImage isKindOfClass:[UIImageView class]])
            OGSDKBadgeCrop((UIImageView *)views.badgeImage, badge);
    }
    if (views.tagControl != nil)
    {
        CGFloat width = views.tagControl.bounds.size.width;
        CGFloat x = CGRectGetMaxX(title) + (views.nameEmoji != nil ? 25.0f : 4.0f);
        views.tagControl.frame = CGRectMake(x, CGRectGetMidY(title) - 9.0f, width, 18.0f);
        views.tagControl.hidden = CGRectGetMaxX(views.tagControl.frame) > cell.bounds.size.width - 4.0f;
    }
    for (CALayer *layer in views.gradientLayers)
    {
        layer.frame = title;
        if (layer.mask != nil)
            layer.mask.frame = CGRectMake(0, 0, title.size.width, title.size.height);
    }
}

static OGSDKDecorationViews *OGSDKViews(id object, const void *key, UIView *parent)
{
    OGSDKDecorationViews *views = objc_getAssociatedObject(object, key);
    if (views != nil || parent == nil)
        return views;
    views = [[OGSDKDecorationViews alloc] init];
    views.container = [[UIView alloc] initWithFrame:parent.bounds];
    views.container.backgroundColor = [UIColor clearColor];
    views.container.userInteractionEnabled = false;
    views.container.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    views.baseAlpha = parent.alpha;
    views.baseHidden = parent.hidden;
    [parent addSubview:views.container];
    objc_setAssociatedObject(object, key, views, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return views;
}

static id OGSDKMessageModel(UIView *cell)
{
    SEL itemSelector = NSSelectorFromString(@"boundItem");
    id item = [cell respondsToSelector:itemSelector] ? ((id (*)(id, SEL))objc_msgSend)(cell, itemSelector) : nil;
    SEL modelSelector = NSSelectorFromString(@"viewModel");
    return [item respondsToSelector:modelSelector] ? ((id (*)(id, SEL))objc_msgSend)(item, modelSelector) : nil;
}

static id OGSDKModelMember(id model, const char *name)
{
    for (Class cls = [model class]; cls != Nil; cls = class_getSuperclass(cls))
    {
        Ivar ivar = class_getInstanceVariable(cls, name);
        if (ivar != NULL)
            return object_getIvar(model, ivar);
    }
    return nil;
}

static void OGSDKApplyText(OGSDKDecorationViews *views, id model, NSString *name, UIColor *textColor, UIColor *linkColor)
{
    TGModernTextViewModel *text = OGSDKModelMember(model, name.UTF8String);
    if (![text isKindOfClass:[TGModernTextViewModel class]] || (textColor == nil && linkColor == nil))
        return;
    if (views.restores == nil)
        views.restores = [[NSMutableArray alloc] init];
    [views.restores addObject:@{ @"model": text, @"text": text.textColor ?: [NSNull null], @"link": text.linkColor ?: [NSNull null] }];
    if (textColor != nil)
        text.textColor = textColor;
    if (linkColor != nil)
        text.linkColor = linkColor;
    [text refreshPluginColors];
}

static void OGSDKApplyBubbleFont(OGSDKDecorationViews *views, id model, UIFont *font)
{
    if (font == nil)
        return;
    for (NSString *field in @[@"_textModel", @"_captionModel", @"_contactTextModel"])
    {
        TGModernTextViewModel *text = OGSDKModelMember(model, field.UTF8String);
        if (![text isKindOfClass:[TGModernTextViewModel class]])
            continue;
        CGFloat pointSize = text.font != NULL ? CTFontGetSize(text.font) : font.pointSize;
        CTFontRef replacement = CTFontCreateWithName((__bridge CFStringRef)font.fontName, pointSize, NULL);
        if (replacement == NULL)
            continue;
        if (text.font != NULL)
        {
            NSString *probe = @"Привет, как дела? Hello there 0123456789";
            NSAttributedString *originalText = [[NSAttributedString alloc] initWithString:probe
                attributes:@{ (__bridge id)kCTFontAttributeName: (__bridge id)text.font }];
            NSAttributedString *replacementText = [[NSAttributedString alloc] initWithString:probe
                attributes:@{ (__bridge id)kCTFontAttributeName: (__bridge id)replacement }];
            CTLineRef originalLine = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)originalText);
            CTLineRef replacementLine = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)replacementText);
            double originalWidth = CTLineGetTypographicBounds(originalLine, NULL, NULL, NULL);
            double replacementWidth = CTLineGetTypographicBounds(replacementLine, NULL, NULL, NULL);
            CFRelease(originalLine);
            CFRelease(replacementLine);
            if (originalWidth > 0.0 && replacementWidth > originalWidth)
            {
                CGAffineTransform matrix = CGAffineTransformMakeScale(originalWidth / replacementWidth, 1.0);
                CTFontRef compact = CTFontCreateWithName((__bridge CFStringRef)font.fontName, pointSize, &matrix);
                if (compact != NULL)
                {
                    CFRelease(replacement);
                    replacement = compact;
                }
            }
        }
        if (views.restores == nil)
            views.restores = [[NSMutableArray alloc] init];
        [views.restores addObject:@{ @"model": text,
                                      @"font": text.font != NULL ? (__bridge id)text.font : [NSNull null],
                                      @"text": text.textColor ?: [NSNull null],
                                      @"link": text.linkColor ?: [NSNull null] }];
        text.font = replacement;
        [text refreshPluginColors];
        CFRelease(replacement);
    }
}

static void OGSDKApplyMessageModel(OGSDKDecorationViews *views, id model, NSDictionary *state)
{
    if (model == nil)
        return;
    NSDictionary *bubble = [state[@"bubble"] isKindOfClass:[NSDictionary class]] ? state[@"bubble"] : nil;
    TGTextMessageBackgroundViewModel *background = OGSDKModelMember(model, "_backgroundModel");
    if ([background isKindOfClass:[TGTextMessageBackgroundViewModel class]] && bubble.count != 0)
    {
        if (views.restores == nil)
            views.restores = [[NSMutableArray alloc] init];
        [views.restores addObject:@{ @"bubble": background }];
        [background setPluginBubbleStyle:bubble];
    }
    UIColor *text = OGSDKColor(state[@"text_color"]);
    UIColor *link = OGSDKColor(state[@"link_color"]);
    UIColor *name = OGSDKColor(state[@"name_color"]);
    for (NSString *field in @[@"_textModel", @"_captionModel", @"_contactTextModel"])
        OGSDKApplyText(views, model, field, text, link);
    for (NSString *field in @[@"_authorNameModel", @"_forwardedHeaderModel", @"_replyHeaderModel"])
        OGSDKApplyText(views, model, field, name, nil);
    id reply = OGSDKModelMember(model, "_replyHeaderModel");
    OGSDKApplyText(views, reply, @"_nameModel", name, nil);
    OGSDKApplyText(views, reply, @"_textModel", text, link);
    TGModernTextViewModel *author = OGSDKModelMember(model, "_authorNameModel");
    NSArray *gradientColors = [state[@"name_gradient"] isKindOfClass:[NSArray class]] ? state[@"name_gradient"] : nil;
    UIView *nameView = [author isKindOfClass:[TGModernTextViewModel class]] ? [author boundView] : nil;
    if (nameView != nil && gradientColors.count >= 2 && gradientColors.count <= 4)
    {
        NSMutableArray *colors = [[NSMutableArray alloc] init];
        for (id value in gradientColors)
        {
            UIColor *color = OGSDKColor(value);
            if (color != nil)
                [colors addObject:(id)color.CGColor];
        }
        if (colors.count >= 2)
        {
            CAGradientLayer *layer = [CAGradientLayer layer];
            layer.colors = colors;
            layer.frame = nameView.bounds;
            layer.startPoint = CGPointMake(0, 0);
            layer.endPoint = CGPointMake(1, 0);
            CATextLayer *mask = [CATextLayer layer];
            mask.frame = nameView.bounds;
            mask.contentsScale = [UIScreen mainScreen].scale;
            mask.string = author.text;
            mask.font = author.font;
            mask.fontSize = CTFontGetSize(author.font);
            mask.foregroundColor = [UIColor whiteColor].CGColor;
            layer.mask = mask;
            [nameView.layer addSublayer:layer];
            if (views.gradientLayers == nil)
                views.gradientLayers = [[NSMutableArray alloc] init];
            [views.gradientLayers addObject:layer];
        }
    }
    id avatar = OGSDKModelMember(model, "_avatarModel");
    UIView *avatarView = [avatar respondsToSelector:@selector(boundView)] ? [avatar boundView] : nil;
    NSDictionary *frame = [state[@"avatar_frame"] isKindOfClass:[NSDictionary class]] ? state[@"avatar_frame"] : nil;
    NSDictionary *scene = [frame[@"scene"] isKindOfClass:[NSDictionary class]] ? frame[@"scene"] : nil;
    NSString *image = [frame[@"image"] isKindOfClass:[NSString class]] ? frame[@"image"] : nil;
    if (scene == nil && image.length != 0)
        scene = @{ @"size": @[@38, @38], @"layers": @[@{ @"kind": @"image", @"frame": @[@0, @0, @38, @38], @"path": image, @"fit": @"stretch" }] };
    if (avatarView != nil && scene != nil)
    {
        UIView *overlay = [OGPluginSceneView viewWithDescription:scene];
        if (overlay != nil)
        {
            overlay.frame = avatarView.bounds;
            overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            overlay.userInteractionEnabled = false;
            [avatarView addSubview:overlay];
            if (views.overlays == nil)
                views.overlays = [[NSMutableArray alloc] init];
            [views.overlays addObject:overlay];
        }
    }
    if (avatarView != nil)
    {
        CGRect frameInContainer = [avatarView.superview convertRect:avatarView.frame toView:views.container];
        OGSDKAttachAvatar(views, avatarView, frameInContainer);
        OGSDKBadge(views, frameInContainer, NO);
    }
    if (nameView != nil)
    {
        NSDictionary *glow = [state[@"name_glow"] isKindOfClass:[NSDictionary class]] ? state[@"name_glow"] : nil;
        NSDictionary *castShadow = [state[@"name_shadow"] isKindOfClass:[NSDictionary class]] ? state[@"name_shadow"] : nil;
        NSDictionary *shadow = castShadow ?: glow;
        OGSDKApplyNameShadow(views, nameView, shadow);
        if (glow != nil && castShadow != nil)
            OGSDKApplySecondaryNameShadow(views, nameView, author.text, author.font,
                                          author.font != NULL ? CTFontGetSize(author.font) : 14.0f,
                                          name ?: author.textColor, glow);
        OGSDKApplyNameEffect(views, nameView, nameView.bounds, author.text, author.font,
                             author.font != NULL ? CTFontGetSize(author.font) : 14.0f, state[@"name_effect"]);
    }
}

@interface OGPluginSDKDecoration : NSObject

+ (UIView *)sceneViewWithDescription:(NSDictionary *)description;
+ (void)applyMessage:(NSDictionary *)state toCell:(UIView *)cell controller:(UIViewController *)controller;
+ (void)applyDialog:(NSDictionary *)state toCell:(UIView *)cell;
+ (void)applyProfile:(NSDictionary *)state toController:(UIViewController *)controller;
+ (void)updateProfile:(NSDictionary *)state toController:(UIViewController *)controller;
+ (void)resetMessage:(UIView *)cell controller:(UIViewController *)controller;
+ (void)resetDialog:(UIView *)cell;
+ (void)resetProfile:(UIViewController *)controller;
+ (void)reapplyMessage:(UIView *)cell controller:(UIViewController *)controller;
+ (void)baseMessageStateDidChange:(UIView *)cell controller:(UIViewController *)controller;
+ (void)setPlayerTheme:(NSDictionary *)style forTrack:(NSString *)track;
+ (NSDictionary *)playerThemeForTrack:(NSString *)track;

@end

@interface OGPluginSDKDecoration (DialogBindings)

+ (void)installDialogBindings;

@end

@implementation OGPluginSDKDecoration

+ (void)setPlayerTheme:(NSDictionary *)style forTrack:(NSString *)track
{
    if (![NSThread isMainThread] || ![track isKindOfClass:[NSString class]])
        return;
    if (OGSDKPlayerThemes == nil)
        OGSDKPlayerThemes = [[NSMutableDictionary alloc] init];
    if (![style isKindOfClass:[NSDictionary class]] || style.count == 0)
        [OGSDKPlayerThemes removeObjectForKey:track];
    else
        OGSDKPlayerThemes[track] = [style copy];
    [[NSNotificationCenter defaultCenter] postNotificationName:@"OGSDKPlayerThemeChanged" object:nil];
}

+ (NSDictionary *)playerThemeForTrack:(NSString *)track
{
    if (![NSThread isMainThread])
        return nil;
    return OGSDKPlayerThemes[track] ?: OGSDKPlayerThemes[@"*"];
}

+ (UIView *)sceneViewWithDescription:(NSDictionary *)description
{
    if (![NSThread isMainThread])
        return nil;
    return [OGPluginSceneView viewWithDescription:description];
}

+ (void)resetMessage:(UIView *)cell controller:(UIViewController *)controller
{
    if (![NSThread isMainThread])
        return;
    OGSDKDecorationViews *views = objc_getAssociatedObject(cell, &OGSDKMessageViewKey);
    for (NSDictionary *saved in views.restores)
    {
        TGTextMessageBackgroundViewModel *background = saved[@"bubble"];
        if (background != nil)
        {
            [background setPluginBubbleStyle:nil];
            continue;
        }
        TGModernTextViewModel *model = saved[@"model"];
        if (model != nil)
        {
            if (saved[@"font"] != nil)
                model.font = saved[@"font"] == [NSNull null] ? NULL : (__bridge CTFontRef)saved[@"font"];
            model.textColor = saved[@"text"] == [NSNull null] ? nil : saved[@"text"];
            model.linkColor = saved[@"link"] == [NSNull null] ? nil : saved[@"link"];
            [model refreshPluginColors];
        }
    }
    UIView *content = OGSDKMessageContent(cell);
    if (views != nil && content != nil)
    {
        content.alpha = views.baseAlpha;
        content.hidden = views.baseHidden;
    }
    OGSDKRemoveViews(cell, &OGSDKMessageViewKey);
}

+ (void)baseMessageStateDidChange:(UIView *)cell controller:(UIViewController *)controller
{
    OGSDKDecorationViews *views = objc_getAssociatedObject(cell, &OGSDKMessageViewKey);
    UIView *content = OGSDKMessageContent(cell);
    if (views != nil && content != nil)
    {
        views.baseAlpha = content.alpha;
        views.baseHidden = content.hidden;
        [self reapplyMessage:cell controller:controller];
    }
}

+ (void)reapplyMessage:(UIView *)cell controller:(UIViewController *)controller
{
    OGSDKDecorationViews *views = objc_getAssociatedObject(cell, &OGSDKMessageViewKey);
    UIView *content = OGSDKMessageContent(cell);
    if (views == nil || content == nil)
        return;
    NSNumber *alpha = views.state[@"alpha"];
    if ([alpha isKindOfClass:[NSNumber class]])
        content.alpha = views.baseAlpha * MAX(0.0f, MIN(1.0f, alpha.floatValue));
    else
        content.alpha = views.baseAlpha;
    content.hidden = views.baseHidden || ([views.state[@"hidden"] respondsToSelector:@selector(boolValue)] && [views.state[@"hidden"] boolValue]);
}

+ (void)applyMessage:(NSDictionary *)state toCell:(UIView *)cell controller:(UIViewController *)controller
{
    if (![state isKindOfClass:[NSDictionary class]] || ![OGPluginUIBridge validateMessageCell:cell controller:controller generation:state[@"sdk_generation"] messageId:[state[@"message_id"] intValue]])
        return;
    UIView *content = OGSDKMessageContent(cell);
    if (content == nil)
        return;
    CFTimeInterval started = CACurrentMediaTime();
    [self resetMessage:cell controller:controller];
    if (state.count <= 2)
        return;
    OGSDKDecorationViews *views = OGSDKViews(cell, &OGSDKMessageViewKey, content);
    views.state = state;
    if ([state[@"bubble_font"] isKindOfClass:[NSDictionary class]])
    {
        __weak UIView *weakCell = cell;
        __weak UIViewController *weakController = controller;
        NSDictionary *snapshot = [state copy];
        UIFont *bubbleFont = OGSDKChatFont(state[@"bubble_font"], ^{
            UIView *target = weakCell;
            UIViewController *owner = weakController;
            OGSDKDecorationViews *current = target != nil ? objc_getAssociatedObject(target, &OGSDKMessageViewKey) : nil;
            if (current != nil && [current.state isEqualToDictionary:snapshot] && owner != nil &&
                [OGPluginUIBridge validateMessageCell:target controller:owner
                                            generation:snapshot[@"sdk_generation"] messageId:[snapshot[@"message_id"] intValue]])
                [OGPluginSDKDecoration applyMessage:snapshot toCell:target controller:owner];
        });
        OGSDKApplyBubbleFont(views, OGSDKMessageModel(cell), bubbleFont);
    }
    TGModernTextViewModel *author = OGSDKModelMember(OGSDKMessageModel(cell), "_authorNameModel");
    if ([author isKindOfClass:[TGModernTextViewModel class]] && state[@"name_font"] != nil)
    {
        __weak UIView *weakCell = cell;
        __weak UIViewController *weakController = controller;
        NSDictionary *snapshot = [state copy];
        UIFont *font = OGSDKChatFont(state[@"name_font"], ^{
            UIView *target = weakCell;
            UIViewController *owner = weakController;
            OGSDKDecorationViews *current = target != nil ? objc_getAssociatedObject(target, &OGSDKMessageViewKey) : nil;
            if (current != nil && [current.state isEqualToDictionary:snapshot] && owner != nil &&
                [OGPluginUIBridge validateMessageCell:target controller:owner
                                            generation:snapshot[@"sdk_generation"] messageId:[snapshot[@"message_id"] intValue]])
                [OGPluginSDKDecoration applyMessage:snapshot toCell:target controller:owner];
        });
        if (font != nil)
        {
            if (views.restores == nil)
                views.restores = [[NSMutableArray alloc] init];
            [views.restores addObject:@{ @"model": author,
                                          @"font": author.font != NULL ? (__bridge id)author.font : [NSNull null],
                                          @"text": author.textColor ?: [NSNull null],
                                          @"link": author.linkColor ?: [NSNull null] }];
            CTFontRef replacement = CTFontCreateWithName((__bridge CFStringRef)font.fontName, font.pointSize, NULL);
            if (replacement != NULL)
            {
                author.font = replacement;
                CFRelease(replacement);
                [author refreshPluginColors];
            }
        }
    }
    OGSDKApplyMessageModel(views, OGSDKMessageModel(cell), state);
    NSString *badge = [state[@"badge"] isKindOfClass:[NSString class]] ? state[@"badge"] : nil;
    NSString *signature = [state[@"signature"] isKindOfClass:[NSString class]] ? state[@"signature"] : nil;
    UIColor *background = OGSDKColor(state[@"background"]);
    if (background != nil)
    {
        views.backdrop = [[UIView alloc] initWithFrame:content.bounds];
        views.backdrop.backgroundColor = [background colorWithAlphaComponent:0.18f];
        views.backdrop.userInteractionEnabled = false;
        views.backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [content insertSubview:views.backdrop atIndex:0];
    }
    if (badge.length != 0)
    {
        views.badge = OGSDKLabel(views.container, 10.0f);
        views.badge.text = badge;
        views.badge.textAlignment = NSTextAlignmentRight;
        views.badge.transform = CGAffineTransformMakeScale(-1.0f, -1.0f);
        views.badge.frame = CGRectMake(MAX(0.0f, content.bounds.size.width - 92.0f), 3.0f, 86.0f, 17.0f);
    }
    OGSDKAttachTag(views, cell, controller, content, NO);
    if (views.tagControl != nil)
    {
        views.tagControl.transform = CGAffineTransformMakeScale(-1.0f, -1.0f);
        views.tagControl.frame = CGRectMake(MAX(2.0f, content.bounds.size.width - 94.0f), 3.0f, 84.0f, 19.0f);
    }
    if (signature.length != 0)
    {
        views.signature = OGSDKLabel(views.container, 9.0f);
        views.signature.text = signature;
        views.signature.textAlignment = NSTextAlignmentRight;
        views.signature.transform = CGAffineTransformMakeScale(-1.0f, -1.0f);
        views.signature.frame = CGRectMake(MAX(0.0f, content.bounds.size.width - 148.0f), MAX(0.0f, content.bounds.size.height - 21.0f), 142.0f, 17.0f);
        views.signature.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin;
    }
    [self reapplyMessage:cell controller:controller];
    OGPluginCellMetricsRecord(1, (CACurrentMediaTime() - started) * 1000.0);
}

+ (void)resetDialog:(UIView *)cell
{
    if ([NSThread isMainThread])
    {
        if (objc_getAssociatedObject(cell, &OGSDKDialogNameKey) != nil)
        {
            if ([cell isKindOfClass:[TGDialogListCell class]])
            {
                [(TGDialogListCell *)cell setPluginDecorationNameColor:nil gradient:nil];
                [(TGDialogListCell *)cell setPluginDecorationNameFont:nil glow:nil shadow:nil];
                [(TGDialogListCell *)cell setPluginDecorationAccessoryWidth:0];
            }
            if ([cell isKindOfClass:[TGModernConversationTitleView class]])
                [(TGModernConversationTitleView *)cell setPluginNameDecorationColor:nil gradient:nil emojiView:nil];
            objc_setAssociatedObject(cell, &OGSDKDialogNameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if ([cell isKindOfClass:[TGDialogListCell class]])
            [(TGDialogListCell *)cell setPluginDecorationBadgeBackgroundActive:false];
        OGSDKRemoveViews(cell, &OGSDKDialogViewKey);
    }
}

+ (void)applyDialog:(NSDictionary *)state toCell:(UIView *)cell
{
    if (![state isKindOfClass:[NSDictionary class]] || ![OGPluginUIBridge validateDialogCell:cell generation:state[@"sdk_generation"]])
        return;
    [self resetDialog:cell];
    NSString *badge = [state[@"badge"] isKindOfClass:[NSString class]] ? state[@"badge"] : nil;
    NSString *subtitle = [state[@"subtitle"] isKindOfClass:[NSString class]] ? state[@"subtitle"] : nil;
    UIColor *nameColor = OGSDKColor(state[@"name_color"]);
    NSArray *gradient = OGSDKGradientColors(state[@"name_gradient"]);
    UIView *emoji = OGSDKEmojiView(state[@"name_emoji"]);
    NSDictionary *tag = [state[@"clan_tag"] isKindOfClass:[NSDictionary class]] ? state[@"clan_tag"] : nil;
    BOOL decoratesName = nameColor != nil || gradient != nil || emoji != nil;
    decoratesName = decoratesName || state[@"name_font"] != nil || state[@"name_glow"] != nil ||
                    state[@"name_shadow"] != nil || state[@"name_effect"] != nil || tag != nil ||
                    state[@"name_scale"] != nil;
    if ([cell isKindOfClass:[TGModernConversationTitleView class]])
    {
        if (decoratesName)
        {
            [(TGModernConversationTitleView *)cell setPluginNameDecorationColor:nameColor gradient:gradient emojiView:emoji];
            objc_setAssociatedObject(cell, &OGSDKDialogNameKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if (decoratesName && [cell isKindOfClass:[TGDialogListCell class]])
    {
        [(TGDialogListCell *)cell setPluginDecorationNameColor:nameColor gradient:gradient];
        NSString *tagText = [tag[@"text"] isKindOfClass:[NSString class]] ? tag[@"text"] : nil;
        CGFloat tagWidth = 0.0f;
        if (tagText.length > 0 && tagText.length <= 32)
        {
            CGSize tagSize = [tagText sizeWithFont:[UIFont boldSystemFontOfSize:10.0f]];
            tagWidth = MIN(180.0f, MAX(62.0f, tagSize.width + 14.0f)) + 4.0f;
        }
        [(TGDialogListCell *)cell setPluginDecorationAccessoryWidth:(emoji != nil ? 22.0f : 0.0f) + tagWidth];
        __weak UIView *weakCell = cell;
        NSDictionary *snapshot = [state copy];
        UIFont *font = OGSDKChatFont(state[@"name_font"], ^{
            UIView *target = weakCell;
            OGSDKDecorationViews *current = target != nil ? objc_getAssociatedObject(target, &OGSDKDialogViewKey) : nil;
            if (current != nil && [current.state isEqualToDictionary:snapshot] &&
                [OGPluginUIBridge validateDialogCell:target generation:snapshot[@"sdk_generation"]])
                [OGPluginSDKDecoration applyDialog:snapshot toCell:target];
        });
        if (font == nil && state[@"name_scale"] != nil)
        {
            UIFont *base = [(TGDialogListCell *)cell pluginDecorationBaseNameFont];
            CGFloat scale = MAX(.5f, MIN(2.0f, [state[@"name_scale"] floatValue]));
            font = [UIFont fontWithName:base.fontName size:MAX(9.0f, MIN(32.0f, base.pointSize * scale))];
        }
        [(TGDialogListCell *)cell setPluginDecorationNameFont:font glow:state[@"name_glow"] shadow:state[@"name_shadow"]];
        objc_setAssociatedObject(cell, &OGSDKDialogNameKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (badge.length == 0 && subtitle.length == 0 && state[@"avatar_frame"] == nil &&
        state[@"background_image"] == nil && state[@"background_scene"] == nil && emoji == nil &&
        state[@"avatar_shape"] == nil && state[@"avatar_ring"] == nil &&
        state[@"badge_image"] == nil && state[@"clan_tag"] == nil &&
        state[@"name_effect"] == nil && state[@"name_font"] == nil)
        return;
    UIView *parent = [cell isKindOfClass:[UITableViewCell class]] ? [(UITableViewCell *)cell contentView] : cell;
    OGSDKDecorationViews *views = OGSDKViews(cell, &OGSDKDialogViewKey, parent);
    views.state = state;
    id background = state[@"background_scene"] ?: state[@"background_image"];
    if (background != nil)
    {
        views.backdrop = OGSDKMediaView(background, CGSizeMake(MAX(1.0f, parent.bounds.size.width), MAX(1.0f, parent.bounds.size.height)));
        views.backdrop.frame = parent.bounds;
        views.backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        if (views.backdrop != nil)
            [parent insertSubview:views.backdrop atIndex:0];
    }
    if (state[@"avatar_frame"] != nil)
    {
        views.avatarFrame = OGSDKMediaView(state[@"avatar_frame"], CGSizeMake(72.0f, 72.0f));
        if (views.avatarFrame != nil)
            [views.container addSubview:views.avatarFrame];
    }
    if (emoji != nil)
    {
        views.nameEmoji = emoji;
        [views.container addSubview:emoji];
    }
    if ([cell isKindOfClass:[TGDialogListCell class]])
    {
        TGDialogListCell *dialog = (TGDialogListCell *)cell;
        CGRect avatar = [dialog pluginDecorationAvatarRect];
        OGSDKAttachAvatar(views, [dialog pluginDecorationAvatarView], avatar);
        if (OGSDKBadge(views, avatar, YES) != nil)
            [dialog setPluginDecorationBadgeBackgroundActive:true];
        OGSDKAttachTag(views, cell, nil, parent, YES);
        NSDictionary *effect = [state[@"name_effect"] isKindOfClass:[NSDictionary class]] ? state[@"name_effect"] : nil;
        if (effect != nil)
        {
            CGRect title = [dialog pluginDecorationNameRect];
            UIFont *titleFont = OGSDKChatFont(state[@"name_font"], nil);
            if (titleFont == nil)
            {
                UIFont *base = [dialog pluginDecorationBaseNameFont];
                CGFloat scale = state[@"name_scale"] != nil ? MAX(.5f, MIN(2.0f, [state[@"name_scale"] floatValue])) : 1.0f;
                titleFont = [UIFont fontWithName:base.fontName size:MAX(9.0f, MIN(32.0f, base.pointSize * scale))];
            }
            if (titleFont == nil)
                titleFont = [UIFont boldSystemFontOfSize:16.0f];
            OGSDKApplyNameEffect(views, views.container, title, dialog.titleText,
                                 (__bridge CFTypeRef)(titleFont.fontName), titleFont.pointSize, effect);
        }
    }
    if (badge.length != 0)
    {
        views.badge = OGSDKLabel(views.container, 10.0f);
        views.badge.text = badge;
        views.badge.textAlignment = NSTextAlignmentRight;
        views.badge.frame = CGRectMake(MAX(65.0f, parent.bounds.size.width - 110.0f), 4.0f, 78.0f, 17.0f);
    }
    if (subtitle.length != 0)
    {
        views.signature = OGSDKLabel(views.container, 11.0f);
        views.signature.text = subtitle;
        views.signature.frame = CGRectMake(72.0f, MAX(0.0f, parent.bounds.size.height - 21.0f), MAX(0.0f, parent.bounds.size.width - 150.0f), 17.0f);
        views.signature.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    }
    OGSDKLayoutDialog(cell);
}

+ (void)resetProfile:(UIViewController *)controller
{
    if ([NSThread isMainThread])
    {
        [OGPluginProfile resetController:controller];
        OGSDKRemoveViews(controller, &OGSDKProfileViewKey);
    }
}

+ (void)applyProfile:(NSDictionary *)state toController:(UIViewController *)controller
{
    if (![state isKindOfClass:[NSDictionary class]] || ![OGPluginUIBridge validateProfileController:controller generation:state[@"sdk_generation"]])
        return;
    [self resetProfile:controller];
    if ([state[@"style"] isKindOfClass:[NSDictionary class]])
        [OGPluginProfile applyStyle:state[@"style"] toController:controller];
    NSArray *nameGradient = OGSDKGradientColors(state[@"name_gradient"]);
    UIColor *nameColor = OGSDKColor(state[@"name_color"]) ?: [nameGradient firstObject];
    UIView *frame = OGSDKMediaView(state[@"avatar_frame"], CGSizeMake(112.0f, 112.0f));
    UIView *emoji = OGSDKEmojiView(state[@"name_emoji"]);
    if (frame != nil || emoji != nil || nameColor != nil)
        [OGPluginProfile applyAvatarFrameView:frame nameEmojiView:emoji nameColor:nameColor gradient:nameGradient toController:controller];
    [OGPluginProfile applyFields:state[@"fields"] buttons:state[@"buttons"] toController:controller];
    [OGPluginProfile applyRows:state[@"rows"] order:state[@"profile_order"] hiddenSections:state[@"hidden_sections"] toController:controller];
}

+ (void)updateProfile:(NSDictionary *)state toController:(UIViewController *)controller
{
    if (![state isKindOfClass:[NSDictionary class]] || ![OGPluginUIBridge validateProfileController:controller generation:state[@"sdk_generation"]])
        return;
    if (state[@"avatar_frame"] != nil || state[@"name_emoji"] != nil || state[@"name_color"] != nil || state[@"name_gradient"] != nil)
    {
        NSArray *gradient = OGSDKGradientColors(state[@"name_gradient"]);
        UIColor *color = OGSDKColor(state[@"name_color"]) ?: [gradient firstObject];
        UIView *frame = OGSDKMediaView(state[@"avatar_frame"], CGSizeMake(112.0f, 112.0f));
        UIView *emoji = OGSDKEmojiView(state[@"name_emoji"]);
        [OGPluginProfile applyAvatarFrameView:frame nameEmojiView:emoji nameColor:color gradient:gradient toController:controller];
    }
    if (state[@"buttons"] != nil)
        [OGPluginProfile applyFields:nil buttons:state[@"buttons"] toController:controller];
    if (state[@"rows"] != nil || state[@"profile_order"] != nil || state[@"hidden_sections"] != nil)
        [OGPluginProfile applyRows:state[@"rows"] order:state[@"profile_order"] hiddenSections:state[@"hidden_sections"] toController:controller];
}

@end

static IMP OGSDKDialogOriginalReset = NULL;
static IMP OGSDKDialogOriginalReuse = NULL;
static IMP OGSDKDialogOriginalMove = NULL;
static IMP OGSDKDialogOriginalLayout = NULL;
static IMP OGSDKTitleOriginalMove = NULL;
static IMP OGSDKTitleOriginalSetTitle = NULL;
static void OGSDKTitleBind(UIView *title);

static UIViewController *OGSDKDialogController(UIView *cell)
{
    UIResponder *responder = cell.nextResponder;
    while (responder != nil && ![responder isKindOfClass:[UIViewController class]])
        responder = responder.nextResponder;
    return (UIViewController *)responder;
}

static void OGSDKDialogBind(id cell)
{
    if (!OGPluginUIWants(OGPluginUIInterestSDKDialog))
        return;
    SEL peerSelector = NSSelectorFromString(@"conversationId");
    if (![cell respondsToSelector:peerSelector])
        return;
    int64_t peerId = ((int64_t (*)(id, SEL))objc_msgSend)(cell, peerSelector);
    if (peerId == 0)
        return;
    SEL titleSelector = NSSelectorFromString(@"titleText");
    NSString *title = [cell respondsToSelector:titleSelector] ? ((id (*)(id, SEL))objc_msgSend)(cell, titleSelector) : nil;
    OGPluginUIDialogCellBind(cell, OGSDKDialogController(cell), @{ @"id": @(peerId), @"title": [title isKindOfClass:[NSString class]] ? title : @"" });
}

static void OGSDKDialogBindVisible(UIView *root, Class cls)
{
    if ([root isKindOfClass:cls])
        OGSDKDialogBind(root);
    else if ([root isKindOfClass:[TGModernConversationTitleView class]])
        OGSDKTitleBind(root);
    for (UIView *child in root.subviews)
        OGSDKDialogBindVisible(child, cls);
}

static void OGSDKDialogReset(id cell, SEL selector, BOOL animated)
{
    if (OGSDKDialogOriginalReset != NULL)
        ((void (*)(id, SEL, BOOL))OGSDKDialogOriginalReset)(cell, selector, animated);
    OGSDKDialogBind(cell);
}

static void OGSDKDialogReuse(id cell, SEL selector)
{
    OGPluginUIDialogCellUnbind(cell);
    if (OGSDKDialogOriginalReuse != NULL)
        ((void (*)(id, SEL))OGSDKDialogOriginalReuse)(cell, selector);
}

static void OGSDKDialogMoved(id cell, SEL selector)
{
    if (OGSDKDialogOriginalMove != NULL)
        ((void (*)(id, SEL))OGSDKDialogOriginalMove)(cell, selector);
    if (((UIView *)cell).window != nil)
        OGSDKDialogBind(cell);
    else
        OGPluginUIDialogCellUnbind(cell);
}

static void OGSDKDialogLayout(id cell, SEL selector)
{
    CFTimeInterval started = CACurrentMediaTime();
    if (OGSDKDialogOriginalLayout != NULL)
        ((void (*)(id, SEL))OGSDKDialogOriginalLayout)(cell, selector);
    OGSDKLayoutDialog(cell);
    OGPluginCellMetricsRecord(0, (CACurrentMediaTime() - started) * 1000.0);
}

static UIViewController *OGSDKTitleController(UIView *title)
{
    id delegate = [(TGModernConversationTitleView *)title delegate];
    if ([delegate isKindOfClass:NSClassFromString(@"TGModernConversationController")])
        return delegate;
    UIViewController *controller = OGSDKDialogController(title);
    if ([controller isKindOfClass:NSClassFromString(@"TGModernConversationController")])
        return controller;
    UIWindow *window = title.window;
    controller = window.rootViewController;
    while ([controller isKindOfClass:[UINavigationController class]])
        controller = [(UINavigationController *)controller topViewController];
    if ([controller isKindOfClass:NSClassFromString(@"TGModernConversationController")])
    {
        id currentTitle = [controller respondsToSelector:NSSelectorFromString(@"titleView")] ?
            ((id (*)(id, SEL))objc_msgSend)(controller, NSSelectorFromString(@"titleView")) : nil;
        if (currentTitle == title)
            return controller;
    }
    return nil;
}

static void OGSDKTitleBind(UIView *title)
{
    if (!OGPluginUIWants(OGPluginUIInterestSDKDialog) || title.window == nil)
        return;
    UIViewController *controller = OGSDKTitleController(title);
    int64_t peer = [OGPluginUIBridge peerIdForConversationController:controller];
    if (peer == 0)
        return;
    NSString *text = [(TGModernConversationTitleView *)title title];
    OGPluginUIDialogCellBind(title, controller, @{ @"id": @(peer), @"title": text ?: @"" });
}

static void OGSDKTitleMoved(id title, SEL selector)
{
    if (OGSDKTitleOriginalMove != NULL)
        ((void (*)(id, SEL))OGSDKTitleOriginalMove)(title, selector);
    if (((UIView *)title).window != nil)
        OGSDKTitleBind(title);
    else
        OGPluginUIDialogCellUnbind(title);
}

static void OGSDKTitleSetTitle(id title, SEL selector, NSString *text)
{
    if (OGSDKTitleOriginalSetTitle != NULL)
        ((void (*)(id, SEL, id))OGSDKTitleOriginalSetTitle)(title, selector, text);
    OGSDKTitleBind(title);
}

static void OGSDKInstallMethod(Class cls, SEL selector, IMP replacement, IMP *original)
{
    Method method = class_getInstanceMethod(cls, selector);
    if (method == NULL)
        return;
    *original = method_getImplementation(method);
    if (!class_addMethod(cls, selector, replacement, method_getTypeEncoding(method)))
        method_setImplementation(class_getInstanceMethod(cls, selector), replacement);
}

@implementation OGPluginSDKDecoration (DialogBindings)

+ (void)installDialogBindings
{
    static bool installed = false;
    if (installed || ![NSThread isMainThread])
        return;
    Class cls = NSClassFromString(@"TGDialogListCell");
    if (cls == Nil)
        return;
    installed = true;
    OGSDKInstallMethod(cls, NSSelectorFromString(@"resetView:"), (IMP)OGSDKDialogReset, &OGSDKDialogOriginalReset);
    OGSDKInstallMethod(cls, @selector(prepareForReuse), (IMP)OGSDKDialogReuse, &OGSDKDialogOriginalReuse);
    OGSDKInstallMethod(cls, @selector(didMoveToWindow), (IMP)OGSDKDialogMoved, &OGSDKDialogOriginalMove);
    OGSDKInstallMethod(cls, @selector(layoutSubviews), (IMP)OGSDKDialogLayout, &OGSDKDialogOriginalLayout);
    Class titleClass = NSClassFromString(@"TGModernConversationTitleView");
    if (titleClass != Nil)
    {
        OGSDKInstallMethod(titleClass, @selector(didMoveToWindow), (IMP)OGSDKTitleMoved, &OGSDKTitleOriginalMove);
        OGSDKInstallMethod(titleClass, @selector(setTitle:), (IMP)OGSDKTitleSetTitle, &OGSDKTitleOriginalSetTitle);
    }
    UIWindow *window = [UIApplication sharedApplication].keyWindow;
    if (window != nil)
        OGSDKDialogBindVisible(window, cls);
}

@end

@interface OGSDKInputHolder : NSObject

@property (nonatomic, weak) UIViewController *controller;
@property (nonatomic, weak) UIView *panel;
@property (nonatomic, strong) NSMutableArray *buttons;
@property (nonatomic) CGRect sourceFrame;
@property (nonatomic) CGRect appliedFrame;
@property (nonatomic) bool adjusted;

- (void)clicked:(UIButton *)sender;

@end

@implementation OGSDKInputHolder

- (void)clicked:(UIButton *)sender
{
    NSString *identifier = objc_getAssociatedObject(sender, _cmd);
    OGPluginUIInputButtonPressed(self.controller, identifier);
}

@end

static IMP OGSDKInputOriginalLayout = NULL;

static UIView *OGSDKInputProperty(id object, NSString *name)
{
    SEL selector = NSSelectorFromString(name);
    id value = [object respondsToSelector:selector] ? ((id (*)(id, SEL))objc_msgSend)(object, selector) : nil;
    return [value isKindOfClass:[UIView class]] ? value : nil;
}

static void OGSDKInputLayout(id panel)
{
    OGSDKInputHolder *holder = objc_getAssociatedObject(panel, &OGSDKInputKey);
    if (holder == nil)
        return;
    UIView *field = OGSDKInputProperty(panel, @"fieldBackground");
    UIView *clip = OGSDKInputProperty(panel, @"inputFieldClippingContainer");
    if (field == nil || clip == nil)
        return;
    CGRect original = clip.frame;
    if (holder.adjusted && CGRectEqualToRect(original, holder.appliedFrame))
        original = holder.sourceFrame;
    holder.sourceFrame = original;
    holder.adjusted = false;
    CGFloat right = CGRectGetMaxX(field.frame) - 7.0f;
    for (NSString *property in @[ @"sendButton", @"micButton", @"broadcastButton", @"senderButton" ])
    {
        UIView *systemButton = OGSDKInputProperty(panel, property);
        if (systemButton != nil && !systemButton.hidden && systemButton.alpha > 0.01f && CGRectIntersectsRect(systemButton.frame, field.frame))
            right = MIN(right, CGRectGetMinX(systemButton.frame) - 5.0f);
    }
    NSInteger shown = MIN(3, holder.buttons.count);
    CGFloat size = 26.0f;
    CGFloat available = right - CGRectGetMinX(original) - 75.0f;
    shown = MIN(shown, MAX(0, (NSInteger)floor(available / (size + 2.0f))));
    CGFloat left = right - shown * (size + 2.0f);
    for (NSUInteger index = 0; index < holder.buttons.count; index++)
    {
        UIButton *button = holder.buttons[index];
        button.hidden = (NSInteger)index >= shown;
        if (!button.hidden)
            button.frame = CGRectMake(left + index * (size + 2.0f), CGRectGetMidY(field.frame) - size / 2.0f, size, size);
    }
    if (shown != 0)
    {
        CGRect adjusted = original;
        adjusted.size.width = MAX(0.0f, MIN(original.size.width, left - CGRectGetMinX(original) - 3.0f));
        clip.frame = adjusted;
        holder.appliedFrame = adjusted;
        holder.adjusted = true;
    }
    else
        clip.frame = original;
}

static void OGSDKInputPanelLayout(id panel, SEL selector)
{
    if (OGSDKInputOriginalLayout != NULL)
        ((void (*)(id, SEL))OGSDKInputOriginalLayout)(panel, selector);
    OGSDKInputLayout(panel);
}

@interface OGPluginSDKInput : NSObject

+ (void)updateButtons:(NSArray *)buttons controller:(UIViewController *)controller;

@end

@implementation OGPluginSDKInput

+ (void)updateButtons:(NSArray *)buttons controller:(UIViewController *)controller
{
    if (![NSThread isMainThread] || ![buttons isKindOfClass:[NSArray class]] || controller == nil)
        return;
    Ivar ivar = class_getInstanceVariable([controller class], "_inputTextPanel");
    id panel = ivar != NULL ? object_getIvar(controller, ivar) : nil;
    if (![panel isKindOfClass:[UIView class]])
        return;
    static bool installed = false;
    if (!installed)
    {
        OGSDKInstallMethod([panel class], @selector(layoutSubviews), (IMP)OGSDKInputPanelLayout, &OGSDKInputOriginalLayout);
        installed = true;
    }
    OGSDKInputHolder *holder = objc_getAssociatedObject(panel, &OGSDKInputKey);
    if (holder == nil)
    {
        holder = [[OGSDKInputHolder alloc] init];
        holder.buttons = [[NSMutableArray alloc] init];
        holder.panel = panel;
        objc_setAssociatedObject(panel, &OGSDKInputKey, holder, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    holder.controller = controller;
    for (UIButton *button in holder.buttons)
        [button removeFromSuperview];
    [holder.buttons removeAllObjects];
    for (NSDictionary *description in buttons)
    {
        if (holder.buttons.count >= 3 || ![description isKindOfClass:[NSDictionary class]])
            break;
        NSString *identifier = description[@"id"];
        NSString *icon = description[@"icon"];
        if (![identifier isKindOfClass:[NSString class]] || identifier.length == 0 || ![icon isKindOfClass:[NSString class]])
            continue;
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        [button setTitle:icon forState:UIControlStateNormal];
        [button setTitleColor:TGPresentation.current.pallete.chatInputButtonColor forState:UIControlStateNormal];
        button.titleLabel.font = [UIFont systemFontOfSize:18.0f];
        button.accessibilityLabel = icon;
        [button addTarget:holder action:@selector(clicked:) forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(button, @selector(clicked:), identifier, OBJC_ASSOCIATION_COPY_NONATOMIC);
        [panel addSubview:button];
        [holder.buttons addObject:button];
    }
    [panel setNeedsLayout];
    OGSDKInputLayout(panel);
}

@end

#endif
