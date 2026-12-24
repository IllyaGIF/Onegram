#import "TGMessageContextMenu.h"
#import "TGPresentation.h"
#import "TGCurrentStyle.h"
#import "../OnegramPlatform/OGPlatformText.h"
#import "TGCollectionItemView.h"
#import "TGApplication.h"
#import "TGOnegramSettings.h"
#import "TGMessageReactionsLayout.h"
#import "TGMessageReactionGlyphView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGFont.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageUtils.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageBlur.h"
#import <QuartzCore/QuartzCore.h>
#import "../OnegramPlatform/OGPlatformGraphics.h"

static void TGMessageContextMenuApplyShadow(UIView *view, CGFloat cornerRadius)
{
    OGPlatformApplyRoundedViewShadow(view, [UIColor blackColor], 0.2f, 4.0f, CGSizeMake(0.0f, 1.0f), cornerRadius);
}

static const CGFloat TGChatActionsMenuScale = 0.82225f;
static const CGFloat TGMessageMenuRowHeight = 44.0f;
static const CGFloat TGMessageMenuSectionSpacing = 8.0f;
static const CGFloat TGMessageMenuReactionItemSize = 44.0f;
static const CGFloat TGMessageMenuReactionInset = 6.0f;
static const NSUInteger TGMessageMenuCollapsedReactionLimit = 8;
static NSString *const TGMessageMenuMoreAction = @"__more";
static NSString *const TGMessageMenuBackAction = @"__back";
static const CGFloat TGMessageMenuIOSMinimumPreviewHeight = 96.0f;
static const NSTimeInterval TGMessageMenuIOSDismissDuration = 0.28;

static id TGMessageMenuInterpolatedValue(id from, id to, CGFloat progress)
{
    if ([from isKindOfClass:[NSNumber class]] && [to isKindOfClass:[NSNumber class]])
        return [NSNumber numberWithDouble:[from doubleValue] + ([to doubleValue] - [from doubleValue]) * progress];
    if (![from isKindOfClass:[NSValue class]] || ![to isKindOfClass:[NSValue class]])
        return nil;
    const char *type = [(NSValue *)from objCType];
    if (strcmp(type, @encode(CGPoint)) == 0)
    {
        CGPoint a = [from CGPointValue];
        CGPoint b = [to CGPointValue];
        return [NSValue valueWithCGPoint:CGPointMake(a.x + (b.x - a.x) * progress, a.y + (b.y - a.y) * progress)];
    }
    if (strcmp(type, @encode(CGRect)) == 0)
    {
        CGRect a = [from CGRectValue];
        CGRect b = [to CGRectValue];
        return [NSValue valueWithCGRect:CGRectMake(a.origin.x + (b.origin.x - a.origin.x) * progress, a.origin.y + (b.origin.y - a.origin.y) * progress, a.size.width + (b.size.width - a.size.width) * progress, a.size.height + (b.size.height - a.size.height) * progress)];
    }
    return nil;
}

static CGFloat TGMessageMenuSpringProgress(CGFloat damping, CGFloat omega, CGFloat time)
{
    if (damping < 1.0f)
    {
        CGFloat dampedOmega = omega * (CGFloat)sqrt(1.0f - damping * damping);
        return 1.0f - (CGFloat)exp(-damping * omega * time) * ((CGFloat)cos(dampedOmega * time) + damping * omega / dampedOmega * (CGFloat)sin(dampedOmega * time));
    }
    return 1.0f - (CGFloat)exp(-omega * time) * (1.0f + omega * time);
}

static void TGMessageMenuAnimateSpring(CALayer *layer, NSString *keyPath, id from, id to, CGFloat damping, NSTimeInterval response, NSTimeInterval delay)
{
    if (layer == nil || from == nil || to == nil)
        return;
    CGFloat omega = 2.0f * (CGFloat)M_PI / (CGFloat)MAX(0.05, response);
    CGFloat decay = MAX(0.01f, MIN(1.0f, damping)) * omega;
    NSTimeInterval duration = MIN(1.2, MAX(0.2, -log(0.002) / decay));
    NSUInteger count = MAX((NSUInteger)2, (NSUInteger)ceil(duration * 60.0) + 1);
    NSMutableArray *values = [[NSMutableArray alloc] initWithCapacity:count];
    NSMutableArray *keyTimes = [[NSMutableArray alloc] initWithCapacity:count];
    for (NSUInteger index = 0; index < count; index++)
    {
        CGFloat fraction = (CGFloat)index / (CGFloat)(count - 1);
        CGFloat progress = index == count - 1 ? 1.0f : TGMessageMenuSpringProgress(damping, omega, fraction * (CGFloat)duration);
        id value = TGMessageMenuInterpolatedValue(from, to, progress);
        if (value == nil)
            return;
        [values addObject:value];
        [keyTimes addObject:[NSNumber numberWithFloat:(float)fraction]];
    }
    CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:keyPath];
    animation.values = values;
    animation.keyTimes = keyTimes;
    animation.duration = duration;
    animation.calculationMode = kCAAnimationLinear;
    if (delay > 0.0)
    {
        animation.beginTime = [layer convertTime:CACurrentMediaTime() fromLayer:nil] + delay;
        animation.fillMode = kCAFillModeBackwards;
    }
    [layer addAnimation:animation forKey:keyPath];
}

static void TGMessageMenuAnimateCurve(CALayer *layer, NSString *keyPath, id from, id to, NSTimeInterval duration, CAMediaTimingFunction *timing, NSTimeInterval delay)
{
    if (layer == nil || from == nil || to == nil)
        return;
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:keyPath];
    animation.fromValue = from;
    animation.toValue = to;
    animation.duration = duration;
    animation.timingFunction = timing;
    if (delay > 0.0)
    {
        animation.beginTime = [layer convertTime:CACurrentMediaTime() fromLayer:nil] + delay;
        animation.fillMode = kCAFillModeBackwards;
    }
    [layer addAnimation:animation forKey:keyPath];
}

static CAMediaTimingFunction *TGMessageMenuDecelerateTiming(void)
{
    return [CAMediaTimingFunction functionWithControlPoints:0.23f :1.0f :0.32f :1.0f];
}

static bool TGMessageMenuTelegramDesignEnabled(void)
{
    return [TGOnegramSettings boolForKey:TGOnegramSettingGeneralMessageMenuTelegramDesign];
}

static bool TGMessageMenuIsInfoAction(NSDictionary *action)
{
    NSString *name = action[@"action"];
    return [action[@"disabled"] boolValue] || [name isEqualToString:@"messageTime"] || [name isEqualToString:@"readDate"] || [name isEqualToString:@"reactedList"] || [name isEqualToString:@"seenList"];
}

static bool TGMessageMenuIsPrimaryAction(NSDictionary *action)
{
    static NSSet *primary = nil;
    if (primary == nil)
        primary = [[NSSet alloc] initWithObjects:@"reply", @"quoteReply", @"edit", @"copy", @"translate", @"pin", @"unpin", @"forward", @"select", @"copyLink", @"saveGif", @"stickerPackInfo", @"stopLiveLocation", @"unvotePoll", @"stopPoll", @"sendCallLog", @"report", @"ban", @"moderate", @"delete", TGMessageMenuMoreAction, nil];
    return [action[@"destructive"] boolValue] || [primary containsObject:action[@"action"]];
}

static void TGMessageMenuAddRoundedRect(CGContextRef context, CGRect rect, CGFloat radius)
{
    CGContextMoveToPoint(context, CGRectGetMinX(rect) + radius, CGRectGetMinY(rect));
    CGContextAddArcToPoint(context, CGRectGetMaxX(rect), CGRectGetMinY(rect), CGRectGetMaxX(rect), CGRectGetMaxY(rect), radius);
    CGContextAddArcToPoint(context, CGRectGetMaxX(rect), CGRectGetMaxY(rect), CGRectGetMinX(rect), CGRectGetMaxY(rect), radius);
    CGContextAddArcToPoint(context, CGRectGetMinX(rect), CGRectGetMaxY(rect), CGRectGetMinX(rect), CGRectGetMinY(rect), radius);
    CGContextAddArcToPoint(context, CGRectGetMinX(rect), CGRectGetMinY(rect), CGRectGetMaxX(rect), CGRectGetMinY(rect), radius);
    CGContextClosePath(context);
}

static UIImage *TGMessageMenuTintedIcon(UIImage *source, UIColor *color)
{
    CGFloat scale = 28.0f / MAX(source.size.width, source.size.height);
    CGSize size = CGSizeMake(source.size.width * scale, source.size.height * scale);
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(28, 28), false, 0);
    [source drawInRect:CGRectMake((28.0f - size.width) / 2.0f, (28.0f - size.height) / 2.0f, size.width, size.height)];
    [color setFill];
    UIRectFillUsingBlendMode(CGRectMake(0, 0, 28, 28), kCGBlendModeSourceIn);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGMessageMenuRenderedIcon(NSString *action, UIColor *color)
{
    NSDictionary *names = @{@"copy": @"msg_copy", @"delete": @"msg_delete", @"moderate": @"msg_delete", @"edit": @"msg_edit", @"forward": @"msg_forward", @"copyLink": @"msg_link", @"pin": @"msg_pin", @"unpin": @"msg_unpin", @"translate": @"msg_translate", @"report": @"msg_report", @"ban": @"msg_report", @"select": @"msg_select", @"unvotePoll": @"msg_unvote", @"stopPoll": @"msg_pollstop", @"save": @"msg_saved", @"messageTime": @"msg_recent", @"saveGif": @"msg_gif", @"stickerPackInfo": @"msg_sticker", @"stopLiveLocation": @"msg_location", @"sendCallLog": @"msg_calls", @"saveMessage": @"msg_saved", @"repeat": @"msg_repeat", @"copyPhoto": @"msg_copy", @"bookmark": @"msg_bookmark", @"removeBookmark": @"msg_bookmark", @"details": @"msg_info", @"removeKeptDeleted": @"msg_delete", @"editHistory": @"msg_recent", @"transcriptionCopy": @"msg_copy", @"transcribeRound": @"msg_translate", @"paidReaction": @"msg_bookmark", @"transcriptionGood": @"msg_translate", @"transcriptionBad": @"msg_translate", @"chatTranslationOn": @"msg_translate", @"chatTranslationOff": @"msg_translate", @"aiTranslateContext": @"msg_translate", @"factCheck": @"msg_info", @"deleteAllMine": @"msg_delete", @"selectFromUser": @"msg_select", @"chatTranslate": @"msg_translate", @"chatOriginal": @"msg_translate", @"chatDeleteMine": @"msg_delete"};
    NSString *name = names[action];
    if (name != nil)
    {
        UIImage *source = [UIImage imageWithContentsOfFile:[[NSBundle mainBundle] pathForResource:name ofType:@"png"]];
        if (source != nil)
            return TGMessageMenuTintedIcon(source, color);
    }
    NSDictionary *shapes = @{@"expand": @"expand", @"reply": @"reply", @"replyPrivately": @"reply", @"quoteReply": @"quote", @"quoteDeleted": @"quote", @"readDate": @"read", @"seenList": @"read", @"ghostRead": @"read", @"reactedList": @"heart", @"customReactions": @"smile", TGMessageMenuMoreAction: @"more", TGMessageMenuBackAction: @"back", @"chevron": @"chevron", @"exportImage": @"picture", @"chatWallpaper": @"picture", @"addToFilters": @"filter", @"aiSummarize": @"sparkles", @"aiSummarizeChat": @"sparkles", @"hideUser": @"hide", @"ocr": @"scan", @"saveToGallery": @"download", @"saveMusic": @"music", @"chatSearch": @"search", @"chatTheme": @"theme", @"chatSummary": @"sparkles", @"chatMarkRead": @"read"};
    NSString *shape = shapes[action];
    if (shape == nil && [action hasPrefix:@"plugin:"])
        shape = @"plugin";
    if (shape == nil)
        return nil;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(28, 28), false, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (context == NULL)
    {
        UIGraphicsEndImageContext();
        return nil;
    }
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.8f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    if ([shape isEqualToString:@"expand"])
    {
        CGContextMoveToPoint(context, 7, 11);
        CGContextAddLineToPoint(context, 14, 18);
        CGContextAddLineToPoint(context, 21, 11);
    }
    else if ([shape isEqualToString:@"reply"])
    {
        CGContextMoveToPoint(context, 11.0f, 7.5f);
        CGContextAddLineToPoint(context, 5.0f, 13.5f);
        CGContextAddLineToPoint(context, 11.0f, 19.5f);
        CGContextMoveToPoint(context, 5.5f, 13.5f);
        CGContextAddLineToPoint(context, 15.0f, 13.5f);
        CGContextAddQuadCurveToPoint(context, 23.0f, 13.5f, 23.0f, 21.5f);
    }
    else if ([shape isEqualToString:@"quote"])
    {
        for (int index = 0; index < 2; index++)
        {
            CGFloat originX = 5.5f + index * 9.5f;
            CGContextAddEllipseInRect(context, CGRectMake(originX, 13.0f, 6.0f, 6.0f));
            CGContextMoveToPoint(context, originX + 0.2f, 16.0f);
            CGContextAddQuadCurveToPoint(context, originX, 9.5f, originX + 5.5f, 7.5f);
        }
    }
    else if ([shape isEqualToString:@"smile"])
    {
        CGContextAddEllipseInRect(context, CGRectMake(5.0f, 5.0f, 18.0f, 18.0f));
        CGContextMoveToPoint(context, 10.0f, 16.5f);
        CGContextAddQuadCurveToPoint(context, 14.0f, 20.0f, 18.0f, 16.5f);
        CGContextMoveToPoint(context, 11.0f, 11.0f);
        CGContextAddLineToPoint(context, 11.0f, 12.0f);
        CGContextMoveToPoint(context, 17.0f, 11.0f);
        CGContextAddLineToPoint(context, 17.0f, 12.0f);
    }
    else if ([shape isEqualToString:@"heart"])
    {
        CGContextMoveToPoint(context, 14.0f, 21.5f);
        CGContextAddCurveToPoint(context, 8.5f, 17.5f, 5.5f, 14.5f, 5.5f, 11.5f);
        CGContextAddCurveToPoint(context, 5.5f, 8.8f, 7.6f, 7.0f, 10.0f, 7.0f);
        CGContextAddCurveToPoint(context, 11.6f, 7.0f, 13.1f, 7.9f, 14.0f, 9.3f);
        CGContextAddCurveToPoint(context, 14.9f, 7.9f, 16.4f, 7.0f, 18.0f, 7.0f);
        CGContextAddCurveToPoint(context, 20.4f, 7.0f, 22.5f, 8.8f, 22.5f, 11.5f);
        CGContextAddCurveToPoint(context, 22.5f, 14.5f, 19.5f, 17.5f, 14.0f, 21.5f);
        CGContextClosePath(context);
    }
    else if ([shape isEqualToString:@"more"])
    {
        CGContextAddEllipseInRect(context, CGRectMake(4.5f, 4.5f, 19.0f, 19.0f));
        CGContextStrokePath(context);
        for (int index = 0; index < 3; index++)
            CGContextFillEllipseInRect(context, CGRectMake(8.6f + index * 4.2f, 12.6f, 2.8f, 2.8f));
    }
    else if ([shape isEqualToString:@"back"])
    {
        CGContextMoveToPoint(context, 16.5f, 7.5f);
        CGContextAddLineToPoint(context, 10.0f, 14.0f);
        CGContextAddLineToPoint(context, 16.5f, 20.5f);
    }
    else if ([shape isEqualToString:@"chevron"])
    {
        CGContextMoveToPoint(context, 11.5f, 8.0f);
        CGContextAddLineToPoint(context, 17.5f, 14.0f);
        CGContextAddLineToPoint(context, 11.5f, 20.0f);
    }
    else if ([shape isEqualToString:@"picture"])
    {
        TGMessageMenuAddRoundedRect(context, CGRectMake(4.5f, 6.5f, 19.0f, 15.0f), 3.5f);
        CGContextMoveToPoint(context, 5.5f, 19.5f);
        CGContextAddLineToPoint(context, 11.0f, 14.0f);
        CGContextAddLineToPoint(context, 15.0f, 18.0f);
        CGContextAddLineToPoint(context, 18.0f, 15.0f);
        CGContextAddLineToPoint(context, 22.5f, 19.5f);
        CGContextAddEllipseInRect(context, CGRectMake(16.0f, 9.5f, 3.2f, 3.2f));
    }
    else if ([shape isEqualToString:@"filter"])
    {
        CGContextMoveToPoint(context, 5.0f, 7.0f);
        CGContextAddLineToPoint(context, 23.0f, 7.0f);
        CGContextAddLineToPoint(context, 16.0f, 15.0f);
        CGContextAddLineToPoint(context, 16.0f, 20.5f);
        CGContextAddLineToPoint(context, 12.0f, 22.5f);
        CGContextAddLineToPoint(context, 12.0f, 15.0f);
        CGContextClosePath(context);
    }
    else if ([shape isEqualToString:@"sparkles"])
    {
        CGPoint centers[2] = {CGPointMake(12.0f, 15.5f), CGPointMake(20.0f, 8.0f)};
        CGFloat radii[2] = {7.5f, 3.5f};
        for (int index = 0; index < 2; index++)
        {
            CGPoint c = centers[index];
            CGFloat r = radii[index];
            CGContextMoveToPoint(context, c.x, c.y - r);
            CGContextAddQuadCurveToPoint(context, c.x, c.y, c.x + r, c.y);
            CGContextAddQuadCurveToPoint(context, c.x, c.y, c.x, c.y + r);
            CGContextAddQuadCurveToPoint(context, c.x, c.y, c.x - r, c.y);
            CGContextAddQuadCurveToPoint(context, c.x, c.y, c.x, c.y - r);
            CGContextClosePath(context);
        }
    }
    else if ([shape isEqualToString:@"hide"])
    {
        CGContextMoveToPoint(context, 4.0f, 14.0f);
        CGContextAddQuadCurveToPoint(context, 14.0f, 4.0f, 24.0f, 14.0f);
        CGContextAddQuadCurveToPoint(context, 14.0f, 24.0f, 4.0f, 14.0f);
        CGContextAddEllipseInRect(context, CGRectMake(10.5f, 10.5f, 7.0f, 7.0f));
        CGContextMoveToPoint(context, 6.0f, 22.0f);
        CGContextAddLineToPoint(context, 22.0f, 6.0f);
    }
    else if ([shape isEqualToString:@"scan"])
    {
        CGContextMoveToPoint(context, 5.0f, 10.0f);
        CGContextAddLineToPoint(context, 5.0f, 5.0f);
        CGContextAddLineToPoint(context, 10.0f, 5.0f);
        CGContextMoveToPoint(context, 18.0f, 5.0f);
        CGContextAddLineToPoint(context, 23.0f, 5.0f);
        CGContextAddLineToPoint(context, 23.0f, 10.0f);
        CGContextMoveToPoint(context, 23.0f, 18.0f);
        CGContextAddLineToPoint(context, 23.0f, 23.0f);
        CGContextAddLineToPoint(context, 18.0f, 23.0f);
        CGContextMoveToPoint(context, 10.0f, 23.0f);
        CGContextAddLineToPoint(context, 5.0f, 23.0f);
        CGContextAddLineToPoint(context, 5.0f, 18.0f);
        CGContextMoveToPoint(context, 9.5f, 11.0f);
        CGContextAddLineToPoint(context, 18.5f, 11.0f);
        CGContextMoveToPoint(context, 9.5f, 14.5f);
        CGContextAddLineToPoint(context, 18.5f, 14.5f);
        CGContextMoveToPoint(context, 9.5f, 18.0f);
        CGContextAddLineToPoint(context, 14.5f, 18.0f);
    }
    else if ([shape isEqualToString:@"download"])
    {
        CGContextMoveToPoint(context, 14.0f, 5.0f);
        CGContextAddLineToPoint(context, 14.0f, 17.0f);
        CGContextMoveToPoint(context, 9.0f, 12.0f);
        CGContextAddLineToPoint(context, 14.0f, 17.0f);
        CGContextAddLineToPoint(context, 19.0f, 12.0f);
        CGContextMoveToPoint(context, 5.0f, 17.5f);
        CGContextAddLineToPoint(context, 5.0f, 22.5f);
        CGContextAddLineToPoint(context, 23.0f, 22.5f);
        CGContextAddLineToPoint(context, 23.0f, 17.5f);
    }
    else if ([shape isEqualToString:@"music"])
    {
        CGContextAddEllipseInRect(context, CGRectMake(9.5f, 16.0f, 8.0f, 6.5f));
        CGContextMoveToPoint(context, 17.5f, 19.0f);
        CGContextAddLineToPoint(context, 17.5f, 5.0f);
        CGContextAddQuadCurveToPoint(context, 18.5f, 9.0f, 23.0f, 10.0f);
    }
    else if ([shape isEqualToString:@"plugin"])
    {
        for (int index = 0; index < 4; index++)
            TGMessageMenuAddRoundedRect(context, CGRectMake(5.5f + (index % 2) * 9.5f, 5.5f + (index / 2) * 9.5f, 7.5f, 7.5f), 2.0f);
    }
    else if ([shape isEqualToString:@"search"])
    {
        CGContextAddEllipseInRect(context, CGRectMake(5.5f, 5.5f, 13.0f, 13.0f));
        CGContextMoveToPoint(context, 16.5f, 16.5f);
        CGContextAddLineToPoint(context, 22.5f, 22.5f);
    }
    else if ([shape isEqualToString:@"theme"])
    {
        CGContextAddEllipseInRect(context, CGRectMake(5.0f, 5.0f, 18.0f, 18.0f));
        CGContextStrokePath(context);
        CGContextMoveToPoint(context, 14.0f, 5.0f);
        CGContextAddArc(context, 14.0f, 14.0f, 9.0f, -(CGFloat)M_PI_2, (CGFloat)M_PI_2, 0);
        CGContextClosePath(context);
        CGContextFillPath(context);
    }
    else
    {
        CGContextMoveToPoint(context, 4, 15);
        CGContextAddLineToPoint(context, 8, 19);
        CGContextAddLineToPoint(context, 16, 9);
        CGContextMoveToPoint(context, 12, 17);
        CGContextAddLineToPoint(context, 14, 19);
        CGContextAddLineToPoint(context, 22, 9);
    }
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGMessageMenuIcon(NSString *action, UIColor *color)
{
    if (action == nil || color == nil)
        return TGMessageMenuRenderedIcon(action, color);
    static NSCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSCache alloc] init];
        cache.countLimit = 96;
    });
    CGColorRef colorRef = color.CGColor;
    const CGFloat *components = CGColorGetComponents(colorRef);
    size_t componentCount = CGColorGetNumberOfComponents(colorRef);
    NSMutableString *cacheKey = [[NSMutableString alloc] initWithString:action];
    for (size_t index = 0; index < componentCount; index++)
        [cacheKey appendFormat:@"|%.4f", (double)components[index]];
    UIImage *image = [cache objectForKey:cacheKey];
    if (image == nil)
    {
        image = TGMessageMenuRenderedIcon(action, color);
        if (image != nil)
            [cache setObject:image forKey:cacheKey];
    }
    return image;
}

static bool TGChatActionIconAvailable(NSString *name)
{
    static NSSet *names = nil;
    if (names == nil)
        names = [[NSSet alloc] initWithObjects:@"ghost", @"compose", @"saved", @"group", @"archive", @"feed", @"day", @"night", nil];
    return [names containsObject:name];
}

static UIImage *TGChatActionIcon(NSString *name, UIColor *color)
{
    if ([name isEqualToString:@"ghost"])
        return [TGPresentation ghostIconWithColor:color side:21.0f];
    if ([name isEqualToString:@"compose"])
        return TGTintedImage([UIImage imageNamed:@"ModernNavigationComposeButtonIcon.png"], color);
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24, 24), false, 0);
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(c, color.CGColor);
    CGContextSetLineWidth(c, 1.65f);
    CGContextSetLineCap(c, kCGLineCapRound);
    CGContextSetLineJoin(c, kCGLineJoinRound);
    if ([name isEqualToString:@"saved"])
    {
        CGContextMoveToPoint(c, 5, 21.5);
        CGContextAddLineToPoint(c, 5, 5);
        CGContextAddQuadCurveToPoint(c, 5, 2.5, 7.5, 2.5);
        CGContextAddLineToPoint(c, 16.5, 2.5);
        CGContextAddQuadCurveToPoint(c, 19, 2.5, 19, 5);
        CGContextAddLineToPoint(c, 19, 21.5);
        CGContextAddLineToPoint(c, 12, 16.5);
        CGContextClosePath(c);
    }
    else if ([name isEqualToString:@"group"])
    {
        CGContextStrokeEllipseInRect(c, CGRectMake(5, 3, 8, 8));
        CGContextMoveToPoint(c, 2, 20);
        CGContextAddCurveToPoint(c, 2, 11.5, 16, 11.5, 16, 20);
        CGContextClosePath(c);
        CGContextMoveToPoint(c, 16, 3.5);
        CGContextAddCurveToPoint(c, 20, 4.5, 20, 10, 16, 11);
        CGContextMoveToPoint(c, 18, 14);
        CGContextAddQuadCurveToPoint(c, 22, 15, 22, 20);
        CGContextAddLineToPoint(c, 19, 20);
    }
    else if ([name isEqualToString:@"archive"])
    {
        CGContextStrokeRect(c, CGRectMake(2, 4, 20, 4));
        CGContextMoveToPoint(c, 4, 8);
        CGContextAddLineToPoint(c, 4, 20);
        CGContextAddLineToPoint(c, 20, 20);
        CGContextAddLineToPoint(c, 20, 8);
        CGContextMoveToPoint(c, 9, 12);
        CGContextAddLineToPoint(c, 15, 12);
    }
    else if ([name isEqualToString:@"feed"])
    {
        CGContextStrokeRect(c, CGRectMake(3, 3, 18, 18));
        CGContextStrokeRect(c, CGRectMake(6, 6, 5, 5));
        for (int y = 7; y <= 16; y += 3)
        {
            CGContextMoveToPoint(c, y < 12 ? 14 : 6, y);
            CGContextAddLineToPoint(c, 18, y);
        }
    }
    else if ([name isEqualToString:@"day"])
    {
        CGContextStrokeEllipseInRect(c, CGRectMake(7, 7, 10, 10));
        CGContextTranslateCTM(c, 12, 12);
        for (int i = 0; i < 8; i++)
        {
            CGContextMoveToPoint(c, 0, 8);
            CGContextAddLineToPoint(c, 0, 10.5);
            CGContextRotateCTM(c, (CGFloat)M_PI / 4);
        }
    }
    else if ([name isEqualToString:@"night"])
    {
        CGContextMoveToPoint(c, 10, 2.5);
        CGContextAddCurveToPoint(c, 5, 3.5, 1, 9, 3, 15);
        CGContextAddCurveToPoint(c, 6, 24, 19, 23, 21.5, 14);
        CGContextAddCurveToPoint(c, 14, 17, 7, 10, 10, 2.5);
    }
    CGContextStrokePath(c);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static CGFloat TGMessageMenuIconHorizontalOffset(UIImage *image)
{
    CGImageRef imageRef = image.CGImage;
    if (imageRef == NULL)
        return 0.0f;
    size_t width = CGImageGetWidth(imageRef);
    size_t height = CGImageGetHeight(imageRef);
    if (width == 0 || height == 0)
        return 0.0f;
    uint8_t *alpha = calloc(width * height, 1);
    if (alpha == NULL)
        return 0.0f;
    CGContextRef context = CGBitmapContextCreate(alpha, width, height, 8, width, NULL, kCGImageAlphaOnly);
    if (context == NULL)
    {
        free(alpha);
        return 0.0f;
    }
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), imageRef);
    CGContextRelease(context);
    size_t minX = width;
    size_t maxX = 0;
    for (size_t y = 0; y < height; y++)
    {
        for (size_t x = 0; x < width; x++)
        {
            if (alpha[y * width + x] > 24)
            {
                minX = MIN(minX, x);
                maxX = MAX(maxX, x);
            }
        }
    }
    free(alpha);
    if (minX > maxX)
        return 0.0f;
    CGFloat contentCenter = ((CGFloat)minX + (CGFloat)maxX + 1.0f) / 2.0f;
    CGFloat scale = image.size.width > FLT_EPSILON ? (CGFloat)width / image.size.width : 1.0f;
    return ((CGFloat)width / 2.0f - contentCenter) / scale;
}

@interface TGMessageMenuContentView : UIView
@end

@implementation TGMessageMenuContentView

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self ? nil : hit;
}

@end

@interface TGMessageMenuStackView : UIScrollView
@end

@implementation TGMessageMenuStackView

- (BOOL)touchesShouldCancelInContentView:(UIView *)__unused view
{
    return true;
}

@end

@implementation TGMessageContextMenu
{
    TGMessageContextMenuStyle _style;
    UIImageView *_backgroundView;
    UIView *_backgroundTint;
    UIControl *_backdrop;
    UIView *_contents;
    UIView *_cardShadow;
    UIView *_toolbarShadow;
    UIView *_toolbar;
    NSArray *_toolbarActions;
    UIView *_tailLarge;
    UIView *_tailSmall;
    CGFloat _menuScale;
    UIView *_card;
    UIScrollView *_rows;
    NSMutableArray *_rowButtons;
    NSMutableArray *_separators;
    UIScrollView *_reactionBar;
    UIImageView *_preview;
    CGRect _sourceRect;
    NSArray *_sections;
    NSMutableDictionary *_accessoryViews;
    NSArray *_reactions;
    NSArray *_chosenReactions;
    bool _customReactionsAvailable;
    UIColor *_surfaceColor;
    UIColor *_textColor;
    UIColor *_destructiveColor;
    UIColor *_separatorColor;
    UIColor *_selectionColor;
    UIButton *_trackedButton;
    bool _trackingMoved;
    CGPoint _trackingStart;
    bool _expanded;
    bool _dismissing;
    __weak UIView *_anchorButton;
    bool _detailedRows;
    NSArray *_pendingActions;
    OGCurrentGlassView *_actionGlass;
    CGPoint _pressPoint;
    CGFloat _scrollStep;
    NSUInteger _collapsedReactionCapacity;
    NSArray *_mainSections;
    NSArray *_moreActions;
    bool _submenuVisible;
    bool _presented;
    bool _reactionsAppeared;
    bool _outgoingLayout;
    UIView *_reactionShadow;
    void (^_dismissCompletion)(void);
    CGFloat _mainReactionY;
    CGFloat _mainPreviewY;
    CGFloat _mainPreviewHeight;
    CGFloat _mainCardY;
    UIScrollView *_stack;
    bool _scrollLayout;
    bool _telegramDesign;
    UIView *_reactionGlassClip;
    OGCurrentGlassView *_reactionGlass;
    CGFloat _stackMaximumOffset;
}

static UIImage *TGMessageMenuBlurredImage(UIView *view, void *bitmap, size_t columns, size_t rows, CGFloat reduction)
{
    const size_t rowLength = columns * 4;
    CGColorSpaceRef deviceSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef canvas = CGBitmapContextCreate(bitmap, columns, rows, 8, rowLength, deviceSpace, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(deviceSpace);
    if (canvas == NULL)
        return nil;
    
    CGContextConcatCTM(canvas, CGAffineTransformMake(reduction, 0.0f, 0.0f, -reduction, 0.0f, (CGFloat)rows));
    UIGraphicsPushContext(canvas);
    bool drawsHierarchy = [view respondsToSelector:@selector(drawViewHierarchyInRect:afterScreenUpdates:)];
    if (drawsHierarchy)
        [view drawViewHierarchyInRect:view.bounds afterScreenUpdates:false];
    else
        [view.layer renderInContext:canvas];
    UIGraphicsPopContext();
    
    int remainingPasses = 3;
    while (remainingPasses-- > 0)
        telegramFastBlur((int)columns, (int)rows, (int)rowLength, bitmap);
    
    CGImageRef blurred = CGBitmapContextCreateImage(canvas);
    CGContextRelease(canvas);
    UIImage *image = blurred == NULL ? nil : [[UIImage alloc] initWithCGImage:blurred];
    CGImageRelease(blurred);
    return image;
}

+ (UIImage *)blurredSnapshotOfView:(UIView *)view
{
    const CGFloat reduction = 0.25f;
    CGSize viewSize = view.bounds.size;
    if (MIN(viewSize.width, viewSize.height) < 1.0f)
        return nil;
    
    size_t columns = (size_t)MAX(1.0f, CGCeil(viewSize.width * reduction));
    size_t rows = (size_t)MAX(1.0f, CGCeil(viewSize.height * reduction));
    void *bitmap = calloc(rows, columns * 4);
    UIImage *image = bitmap == NULL ? nil : TGMessageMenuBlurredImage(view, bitmap, columns, rows, reduction);
    free(bitmap);
    return image;
}

+ (CGFloat)screenScaleForStyle:(TGMessageContextMenuStyle)style
{
    CGSize screenSize = [UIScreen mainScreen].bounds.size;
    CGFloat shortSide = MIN(screenSize.width, screenSize.height);
    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad)
        shortSide = MIN(shortSide, 414.0f);
    CGFloat referenceWidth = style == TGMessageContextMenuStyleAndroid ? 411.0f : 390.0f;
    return MAX(0.6f, MIN(1.2f, shortSide / referenceWidth));
}

+ (TGMessageContextMenuStyle)currentStyle
{
    if ([TGPresentation materialStyle])
        return TGMessageContextMenuStyleAndroid;
    return [TGOnegramSettings integerForKey:TGOnegramSettingGeneralMessageMenuStyle] == TGMessageContextMenuStyleAndroid ? TGMessageContextMenuStyleAndroid : TGMessageContextMenuStyleIOS;
}

- (instancetype)initWithActions:(NSArray *)actions style:(TGMessageContextMenuStyle)style sourceRect:(CGRect)sourceRect previewImage:(UIImage *)previewImage backgroundImage:(UIImage *)backgroundImage
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _style = style;
        _sourceRect = sourceRect;
        _menuScale = 1.0f;
        TGPresentationPallete *pallete = TGPresentation.current.pallete;
        _surfaceColor = pallete.menuBackgroundColor ?: pallete.collectionMenuCellBackgroundColor;
        _textColor = pallete.menuTextColor ?: pallete.textColor;
        _destructiveColor = pallete.menuDestructiveColor ?: pallete.collectionMenuDestructiveColor;
        _separatorColor = pallete.menuSeparatorColor ?: pallete.collectionMenuSeparatorColor;
        _selectionColor = pallete.menuSelectionColor ?: pallete.collectionMenuCellSelectionColor;
        _telegramDesign = style == TGMessageContextMenuStyleIOS && TGMessageMenuTelegramDesignEnabled();
        if (_telegramDesign)
        {
            _separatorColor = [_textColor colorWithAlphaComponent:0.12f];
            _selectionColor = [_textColor colorWithAlphaComponent:pallete.isDark ? 0.14f : 0.09f];
        }
        if (backgroundImage != nil)
        {
            _backgroundView = [[UIImageView alloc] initWithImage:backgroundImage];
            _backgroundView.contentMode = UIViewContentModeScaleToFill;
            [self addSubview:_backgroundView];
        }
        _backgroundTint = [[UIView alloc] init];
        if (style == TGMessageContextMenuStyleIOS)
            _backgroundTint.backgroundColor = pallete.isDark ? [UIColor colorWithWhite:0.0f alpha:backgroundImage != nil ? 0.3f : 0.6f] : [UIColor colorWithWhite:1.0f alpha:backgroundImage != nil ? 0.3f : 0.7f];
        else
            _backgroundTint.backgroundColor = [UIColor clearColor];
        [self addSubview:_backgroundTint];
        _backdrop = [[UIControl alloc] init];
        _backdrop.backgroundColor = [UIColor clearColor];
        [_backdrop addTarget:self action:@selector(outsidePressed) forControlEvents:UIControlEventTouchUpInside];
        if (style == TGMessageContextMenuStyleIOS)
        {
            _stack = [[TGMessageMenuStackView alloc] init];
            _stack.backgroundColor = [UIColor clearColor];
            _stack.showsVerticalScrollIndicator = false;
            _stack.showsHorizontalScrollIndicator = false;
            _stack.scrollsToTop = false;
            _stack.scrollEnabled = false;
            [self addSubview:_stack];
            [_stack addSubview:_backdrop];
        }
        else
            [self addSubview:_backdrop];
        UIView *stackHost = _stack != nil ? (UIView *)_stack : self;
        if (style == TGMessageContextMenuStyleIOS && previewImage != nil && sourceRect.size.width >= 1.0f && sourceRect.size.height >= 1.0f)
        {
            _preview = [[UIImageView alloc] initWithImage:previewImage];
            _preview.userInteractionEnabled = false;
            [stackHost addSubview:_preview];
        }
        _contents = [[TGMessageMenuContentView alloc] init];
        [stackHost addSubview:_contents];
        _cardShadow = [[UIView alloc] init];
        _cardShadow.backgroundColor = [UIColor clearColor];
        [_contents addSubview:_cardShadow];
        if (style == TGMessageContextMenuStyleAndroid)
        {
            _toolbarShadow = [[UIView alloc] init];
            _toolbarShadow.backgroundColor = [UIColor clearColor];
            [_contents addSubview:_toolbarShadow];
            _toolbar = [[UIView alloc] init];
            _toolbar.backgroundColor = _surfaceColor;
            _toolbar.layer.cornerRadius = 16.0f;
            _toolbar.clipsToBounds = true;
            [_toolbarShadow addSubview:_toolbar];
            for (UIView *shadowView in @[_cardShadow, _toolbarShadow])
                TGMessageContextMenuApplyShadow(shadowView, 0.0f);
            _tailLarge = [[UIView alloc] init];
            _tailLarge.backgroundColor = _surfaceColor;
            _tailLarge.userInteractionEnabled = false;
            [_contents addSubview:_tailLarge];
            _tailSmall = [[UIView alloc] init];
            _tailSmall.backgroundColor = _surfaceColor;
            _tailSmall.userInteractionEnabled = false;
            [_contents addSubview:_tailSmall];
        }
        _card = [[UIView alloc] init];
        _card.backgroundColor = _surfaceColor;
        _card.layer.cornerRadius = style == TGMessageContextMenuStyleAndroid ? 16.0f : 14.0f;
        _card.clipsToBounds = true;
        [_cardShadow addSubview:_card];
        _rows = [[UIScrollView alloc] init];
        _rows.showsVerticalScrollIndicator = false;
        _rows.showsHorizontalScrollIndicator = false;
        [_card addSubview:_rows];
        if (_telegramDesign)
        {
            _card.backgroundColor = [UIColor clearColor];
            _actionGlass = [self createGlassView];
            [_card insertSubview:_actionGlass belowSubview:_rows];
        }
        if (style == TGMessageContextMenuStyleIOS)
        {
            _reactionShadow = [[UIView alloc] init];
            _reactionShadow.backgroundColor = _telegramDesign ? [UIColor clearColor] : _surfaceColor;
            _reactionShadow.userInteractionEnabled = false;
            _reactionShadow.hidden = true;
            [_contents addSubview:_reactionShadow];
            if (_telegramDesign)
            {
                _reactionGlassClip = [[UIView alloc] init];
                _reactionGlassClip.userInteractionEnabled = false;
                _reactionGlassClip.clipsToBounds = true;
                _reactionGlassClip.layer.anchorPoint = CGPointZero;
                [_reactionShadow addSubview:_reactionGlassClip];
                _reactionGlass = [self createGlassView];
                [_reactionGlassClip addSubview:_reactionGlass];
            }
        }
        _reactionBar = [[UIScrollView alloc] init];
        _reactionBar.showsVerticalScrollIndicator = false;
        _reactionBar.showsHorizontalScrollIndicator = false;
        _reactionBar.backgroundColor = _telegramDesign ? [UIColor clearColor] : _surfaceColor;
        _reactionBar.clipsToBounds = true;
        _reactionBar.hidden = true;
        [_contents addSubview:_reactionBar];
        
        NSMutableArray *infoActions = [[NSMutableArray alloc] init];
        NSMutableArray *mainActions = [[NSMutableArray alloc] init];
        for (NSDictionary *action in actions)
        {
            NSString *name = action[@"action"];
            if ([name isEqualToString:@"reaction"] || [name isEqualToString:@"removeReaction"])
            {
                UIButton *fallback = [UIButton buttonWithType:UIButtonTypeCustom];
                [fallback setTitle:TGLocalized(@"OnegramSettings.Reactions") forState:UIControlStateNormal];
                [fallback setTitleColor:_textColor forState:UIControlStateNormal];
                fallback.titleLabel.font = TGSystemFontOfSize(16);
                [fallback addTarget:self action:@selector(openReactionPicker) forControlEvents:UIControlEventTouchUpInside];
                [_reactionBar addSubview:fallback];
                _reactionBar.hidden = false;
            }
            else if ([name isEqualToString:@"messageTime"] || [name isEqualToString:@"readDate"] || [name isEqualToString:@"reactedList"] || [name isEqualToString:@"seenList"])
                [infoActions addObject:action];
            else if ([name isEqualToString:@"select"] && style == TGMessageContextMenuStyleAndroid)
                continue;
            else if ([name isEqualToString:@"select"])
            {
                NSMutableDictionary *selectAction = [[NSMutableDictionary alloc] initWithDictionary:action];
                selectAction[@"title"] = TGLocalized(@"Common.Select");
                [mainActions addObject:selectAction];
            }
            else
                [mainActions addObject:action];
        }
        NSArray *order = style == TGMessageContextMenuStyleIOS ? @[@"reply", @"quoteReply", @"edit", @"copy", @"translate", @"pin", @"unpin", @"forward", @"select", @"copyLink", @"saveGif", @"stickerPackInfo", @"stopLiveLocation", @"unvotePoll", @"stopPoll", @"sendCallLog", @"replyPrivately", @"saveMessage", @"repeat", @"copyPhoto", @"bookmark", @"removeBookmark", @"selectFromUser", @"details", @"editHistory", @"factCheck", @"paidReaction", @"transcribeRound", @"transcriptionCopy", @"transcriptionGood", @"transcriptionBad", @"aiSummarize", @"aiSummarizeChat", @"aiTranslateContext", @"ocr", @"exportImage", @"saveToGallery", @"saveMusic", @"addToFilters", @"hideUser", @"quoteDeleted", @"ghostRead", @"chatTranslationOn", @"chatTranslationOff", @"deleteAllMine", @"removeKeptDeleted", TGMessageMenuMoreAction, @"report", @"ban", @"moderate", @"delete"] : @[@"reply", @"edit", @"copy", @"pin", @"unpin", @"translate", @"copyLink", @"forward", @"saveGif", @"stickerPackInfo", @"stopLiveLocation", @"unvotePoll", @"stopPoll", @"sendCallLog", @"saveMessage", @"repeat", @"copyPhoto", @"bookmark", @"removeBookmark", @"details", @"quoteReply", @"replyPrivately", @"paidReaction", @"editHistory", @"transcribeRound", @"transcriptionCopy", @"transcriptionGood", @"transcriptionBad", @"ghostRead", @"removeKeptDeleted", @"report", @"ban", @"moderate", @"delete"];
        [mainActions sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSDictionary *left, NSDictionary *right)
        {
            NSUInteger l = [order indexOfObject:left[@"action"]];
            NSUInteger r = [order indexOfObject:right[@"action"]];
            bool lDestructive = [left[@"destructive"] boolValue];
            bool rDestructive = [right[@"destructive"] boolValue];
            if (lDestructive != rDestructive)
                return lDestructive ? NSOrderedDescending : NSOrderedAscending;
            return l < r ? NSOrderedAscending : (l > r ? NSOrderedDescending : NSOrderedSame);
        }];
        if (style == TGMessageContextMenuStyleAndroid)
        {
            NSArray *toolOrder = @[@"reply", @"delete", @"moderate", @"copy", @"forward"];
            NSMutableArray *tools = [[NSMutableArray alloc] init];
            for (NSString *name in toolOrder)
            {
                for (NSDictionary *action in [mainActions copy])
                {
                    if ([action[@"action"] isEqualToString:name] && tools.count < 4)
                    {
                        [tools addObject:action];
                        [mainActions removeObject:action];
                    }
                }
            }
            _toolbarActions = tools;
            for (NSUInteger i = 0; i < tools.count; i++)
            {
                NSDictionary *action = tools[i];
                UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
                button.tag = (NSInteger)i;
                button.accessibilityLabel = action[@"title"];
                UIColor *color = [action[@"destructive"] boolValue] ? _destructiveColor : _textColor;
                UIImage *icon = TGMessageMenuIcon(action[@"action"], color);
                [button setImage:icon forState:UIControlStateNormal];
                CGFloat iconOffset = CGRound(TGMessageMenuIconHorizontalOffset(icon) * 2.0f) / 2.0f;
                button.imageEdgeInsets = UIEdgeInsetsMake(0, iconOffset, 0, -iconOffset);
                button.adjustsImageWhenHighlighted = false;
                [button addTarget:self action:@selector(toolPressed:) forControlEvents:UIControlEventTouchUpInside];
                [button addTarget:self action:@selector(rowHighlightChanged:) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter | UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchDragExit | UIControlEventTouchCancel];
                [_toolbar addSubview:button];
            }
        }
        NSMutableArray *sections = [[NSMutableArray alloc] init];
        if (infoActions.count != 0)
            [sections addObject:infoActions];
        if (mainActions.count != 0)
            [sections addObject:mainActions];
        _sections = sections;
        _mainSections = sections;
        [self rebuildRows];
    }
    return self;
}

- (OGCurrentGlassView *)createGlassView
{
    OGCurrentGlassView *glassView = [[OGCurrentGlassView alloc] init];
    glassView.userInteractionEnabled = false;
    [TGCurrentStyle configureGlassView:glassView dark:TGPresentation.current.pallete.isDark];
    glassView.tint = OGCurrentGlassTintPanel;
    return glassView;
}

- (bool)usesGlassRows
{
    return _anchorButton != nil || _telegramDesign;
}

- (void)rebuildRows
{
    for (UIView *view in [_rows.subviews copy])
        [view removeFromSuperview];
    _rowButtons = [[NSMutableArray alloc] init];
    _separators = [[NSMutableArray alloc] init];
    for (NSUInteger section = 0; section < _sections.count; section++)
    {
        if (section != 0)
        {
            UIView *separator = [[UIView alloc] init];
            separator.backgroundColor = _separatorColor;
            [_rows addSubview:separator];
            [_separators addObject:separator];
        }
        for (NSDictionary *action in _sections[section])
        {
            UIButton *button = [self buttonForAction:action];
            [_rows addSubview:button];
            [_rowButtons addObject:button];
        }
    }
    [self setNeedsLayout];
}

- (NSDictionary *)actionForButton:(UIButton *)button
{
    NSUInteger index = [_rowButtons indexOfObjectIdenticalTo:button];
    if (index == NSNotFound)
        return nil;
    for (NSArray *section in _sections)
    {
        if (index < section.count)
            return section[index];
        index -= section.count;
    }
    return nil;
}

- (UIButton *)buttonForAction:(NSDictionary *)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.accessibilityLabel = action[@"title"];
    bool info = [action[@"disabled"] boolValue];
    button.enabled = !info;
    UIColor *color = [action[@"destructive"] boolValue] ? _destructiveColor : _textColor;
    if (info)
        color = [_textColor colorWithAlphaComponent:0.6f];
    if (_anchorButton == nil)
    {
        UIImage *pluginIcon = action[@"iconData"] != nil ? [UIImage imageWithData:action[@"iconData"]] : nil;
        UIImage *icon = pluginIcon != nil ? TGMessageMenuTintedIcon(pluginIcon, color) : TGMessageMenuIcon(action[@"action"], color);
        [button setImage:icon forState:UIControlStateNormal];
        [button setImage:icon forState:UIControlStateDisabled];
    }
    else
        button.titleLabel.adjustsFontSizeToFitWidth = true;
    [button setTitleColor:color forState:UIControlStateNormal];
    [button setTitleColor:color forState:UIControlStateDisabled];
    [button setTitleColor:color forState:UIControlStateHighlighted];
    [button setTitle:action[@"title"] forState:UIControlStateNormal];
    button.titleLabel.font = TGSystemFontOfSize(info ? 14 : 17);
    button.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    button.contentEdgeInsets = UIEdgeInsetsMake(0, _style == TGMessageContextMenuStyleAndroid ? 16 : 14, 0, 14);
    button.titleEdgeInsets = UIEdgeInsetsMake(0, _anchorButton != nil ? 0 : (_style == TGMessageContextMenuStyleAndroid ? 20 : 14), 0, 0);
    if (_telegramDesign)
    {
        button.contentEdgeInsets = UIEdgeInsetsMake(0, 12, 0, 12);
        button.titleEdgeInsets = UIEdgeInsetsMake(0, 12, 0, 0);
        button.layer.cornerRadius = 20;
        button.clipsToBounds = true;
    }
    if (_anchorButton != nil)
    {
        button.contentEdgeInsets = UIEdgeInsetsMake(0, 50, 0, 8);
        button.layer.cornerRadius = 20;
        button.clipsToBounds = true;
    }
    if (_detailedRows)
    {
        NSString *detail = action[@"subtitle"];
        NSString *value = action[@"value"];
        UIColor *accent = TGPresentation.current.pallete.accentColor;
        bool selected = [action[@"selected"] boolValue];
        bool saved = [action[@"emphasized"] boolValue];
        if (selected)
            button.accessibilityTraits |= UIAccessibilityTraitSelected;
        button.accessibilityValue = detail.length ? [NSString stringWithFormat:@"%@ %@", detail, value ?: @""] : value;
        CGFloat trailing = 0;
        if ([action[@"valueIcon"] length])
        {
            UIImageView *icon = [[UIImageView alloc] initWithImage:TGMessageMenuIcon(action[@"valueIcon"], accent)];
            icon.contentMode = UIViewContentModeScaleAspectFit;
            icon.tag = 2;
            trailing = 24;
            [button addSubview:icon];
        }
        else if (value.length)
        {
            UILabel *label = [[UILabel alloc] init];
            label.backgroundColor = [UIColor clearColor];
            label.textColor = selected || saved || !detail.length ? accent : [_textColor colorWithAlphaComponent:0.7f];
            label.font = TGMediumSystemFontOfSize(14);
            label.text = value;
            trailing = MIN(116, ceil([value sizeWithFont:label.font].width) + 4);
            label.tag = 2;
            label.adjustsFontSizeToFitWidth = true;
            label.textAlignment = NSTextAlignmentRight;
            label.userInteractionEnabled = false;
            [button addSubview:label];
        }
        if ([action[@"badge"] isKindOfClass:[UIImage class]])
        {
            UIImageView *badge = [[UIImageView alloc] initWithImage:action[@"badge"]];
            badge.tag = 3;
            [button addSubview:badge];
            trailing += badge.bounds.size.width + 6;
            button.accessibilityValue = [NSString stringWithFormat:@"%@ %@", action[@"badgeLabel"], button.accessibilityValue ?: @""];
        }
        button.titleLabel.font = TGMediumSystemFontOfSize(17);
        button.contentEdgeInsets = UIEdgeInsetsMake(0, 14, detail.length ? 18 : 0, trailing + 20);
        button.titleEdgeInsets = UIEdgeInsetsZero;
        [button setTitleColor:selected ? accent : [color colorWithAlphaComponent:saved || !detail.length ? 1 : 0.84f] forState:UIControlStateNormal];
        if (detail.length)
        {
            UILabel *subtitle = [[UILabel alloc] initWithFrame:CGRectMake(14, 29, 1, 19)];
            subtitle.backgroundColor = [UIColor clearColor];
            subtitle.font = TGSystemFontOfSize(14);
            subtitle.textColor = [_textColor colorWithAlphaComponent:saved ? 0.78f : 0.56f];
            subtitle.text = detail;
            subtitle.userInteractionEnabled = false;
            subtitle.tag = 1;
            [button addSubview:subtitle];
        }
        if (saved)
            button.backgroundColor = [_textColor colorWithAlphaComponent:0.06f];
    }
    button.adjustsImageWhenHighlighted = false;
    [button addTarget:self action:@selector(rowPressed:) forControlEvents:UIControlEventTouchUpInside];
    if (action[@"longPressAction"] != nil)
        [button addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(rowLongPressed:)]];
    if (_detailedRows)
        [button addTarget:self action:@selector(finishAnchoredTouch) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [button addTarget:self action:@selector(rowHighlightChanged:) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [button addTarget:self action:@selector(rowHighlightChanged:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchDragExit | UIControlEventTouchCancel];
    UIView *accessoryView = [_accessoryViews objectForKey:action[@"action"]];
    if (accessoryView != nil && accessoryView.bounds.size.width > FLT_EPSILON)
    {
        UIEdgeInsets contentInsets = button.contentEdgeInsets;
        if (_anchorButton == nil)
            contentInsets.right += accessoryView.bounds.size.width + 8.0f;
        button.contentEdgeInsets = contentInsets;
        [button addSubview:accessoryView];
    }
    else
        [accessoryView removeFromSuperview];
    return button;
}

- (UIView *)accessoryViewForButton:(UIButton *)button
{
    NSString *name = [self actionForButton:button][@"action"];
    UIView *accessoryView = name != nil ? [_accessoryViews objectForKey:name] : nil;
    return accessoryView.superview == button ? accessoryView : nil;
}

- (void)setAccessoryView:(UIView *)accessoryView forAction:(NSString *)action
{
    if (action.length == 0)
        return;
    if (_accessoryViews == nil)
        _accessoryViews = [[NSMutableDictionary alloc] init];
    UIView *previousView = [_accessoryViews objectForKey:action];
    if (previousView != accessoryView)
        [previousView removeFromSuperview];
    if (accessoryView != nil)
    {
        accessoryView.userInteractionEnabled = false;
        [_accessoryViews setObject:accessoryView forKey:action];
    }
    else
        [_accessoryViews removeObjectForKey:action];
    [self rebuildRows];
}

- (void)rowHighlightChanged:(UIButton *)button
{
    [self setRowButton:button highlighted:button.highlighted];
}

- (void)setRowButton:(UIButton *)button highlighted:(bool)highlighted
{
    bool emphasized = _detailedRows && [[self actionForButton:button][@"emphasized"] boolValue];
    button.backgroundColor = highlighted ? _selectionColor : (emphasized ? [_textColor colorWithAlphaComponent:0.06f] : [UIColor clearColor]);
}

- (void)setInfoTitle:(NSString *)title forAction:(NSString *)action
{
    NSMutableArray *sections = [[NSMutableArray alloc] init];
    for (NSArray *section in _mainSections)
    {
        NSMutableArray *items = [[NSMutableArray alloc] init];
        for (NSDictionary *item in section)
        {
            if (![item[@"action"] isEqualToString:action])
                [items addObject:item];
            else if (title.length != 0)
            {
                NSMutableDictionary *updated = [[NSMutableDictionary alloc] initWithDictionary:item];
                updated[@"title"] = title;
                [items addObject:updated];
            }
        }
        if (items.count != 0)
            [sections addObject:items];
    }
    _mainSections = sections;
    if (_submenuVisible)
        return;
    _sections = sections;
    [self rebuildRows];
    [self layoutIfNeeded];
}

- (void)setReactions:(NSArray *)reactions chosenReactions:(NSArray *)chosenReactions customReactionsAvailable:(bool)customReactionsAvailable
{
    NSMutableArray *ordered = [[NSMutableArray alloc] init];
    NSArray *preferred = @[@"❤️", @"🔥", @"👏", @"🙈", @"🐳", @"😈", @"🤡"];
    for (NSString *candidate in preferred)
        for (NSString *reaction in reactions)
            if ([[candidate stringByReplacingOccurrencesOfString:@"\uFE0F" withString:@""] isEqualToString:[reaction stringByReplacingOccurrencesOfString:@"\uFE0F" withString:@""]])
                [ordered addObject:reaction];
    for (NSString *reaction in reactions)
        if (![ordered containsObject:reaction])
            [ordered addObject:reaction];
    _reactions = [TGMessageReactionItem reactionsOrderedForDisplay:ordered];
    _chosenReactions = [chosenReactions copy];
    _customReactionsAvailable = customReactionsAvailable;
    CGFloat previousWidth = _reactionBar.hidden ? 0.0f : _reactionBar.layer.bounds.size.width;
    _reactionBar.hidden = _reactions.count == 0 && !_customReactionsAvailable;
    [self rebuildReactions];
    [self setNeedsLayout];
    if (_presented && !_dismissing)
    {
        [self layoutIfNeeded];
        [self animateReactionsAppearanceFromWidth:previousWidth];
    }
}

- (bool)isChosenReaction:(NSString *)reaction
{
    NSString *key = [TGMessageReactionItem keyForReaction:reaction];
    for (NSString *chosen in _chosenReactions)
        if ([[TGMessageReactionItem keyForReaction:chosen] isEqualToString:key])
            return true;
    return false;
}

- (UIButton *)reactionBarButtonWithIcon:(NSString *)icon tag:(NSInteger)tag accessibilityLabel:(NSString *)accessibilityLabel action:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.tag = tag;
    button.accessibilityLabel = accessibilityLabel;
    [button setImage:TGMessageMenuIcon(icon, _textColor) forState:UIControlStateNormal];
    if (_style == TGMessageContextMenuStyleAndroid)
    {
        button.backgroundColor = [_textColor colorWithAlphaComponent:0.12f];
        button.layer.cornerRadius = (TGMessageMenuReactionItemSize - 4.0f) / 2.0f;
    }
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)rebuildReactions
{
    for (UIView *view in [_reactionBar.subviews copy])
        [view removeFromSuperview];
    NSUInteger capacity = _collapsedReactionCapacity != 0 ? _collapsedReactionCapacity : TGMessageMenuCollapsedReactionLimit;
    bool collapsible = _reactions.count > capacity || _customReactionsAvailable;
    NSUInteger count = _expanded ? _reactions.count : MIN(collapsible ? MAX((NSUInteger)1, capacity - 1) : capacity, _reactions.count);
    for (NSUInteger i = 0; i < count; i++)
    {
        NSString *reaction = _reactions[i];
        TGMessageReactionGlyphButton *button = [[TGMessageReactionGlyphButton alloc] initWithReaction:reaction glyphSide:32.0f];
        button.tag = i;
        button.glyphView.placeholderColor = [_textColor colorWithAlphaComponent:0.12f];
        button.layer.cornerRadius = (TGMessageMenuReactionItemSize - 4.0f) / 2.0f;
        if ([self isChosenReaction:reaction])
            button.backgroundColor = [TGPresentation.current.pallete.accentColor colorWithAlphaComponent:0.2];
        [button addTarget:self action:@selector(reactionPressed:) forControlEvents:UIControlEventTouchUpInside];
        [_reactionBar addSubview:button];
    }
    if (_expanded && _customReactionsAvailable)
        [_reactionBar addSubview:[self reactionBarButtonWithIcon:@"customReactions" tag:-2 accessibilityLabel:TGLocalized(@"MessageReactions.CustomReaction") action:@selector(customReactionsPressed)]];
    if (collapsible || _expanded)
        [_reactionBar addSubview:[self reactionBarButtonWithIcon:@"expand" tag:-1 accessibilityLabel:_expanded ? TGLocalized(@"Common.Cancel") : TGLocalized(@"Common.More") action:@selector(expandPressed)]];
}

- (TGMessageContextMenuStyle)style
{
    return _style;
}

- (CGFloat)menuScale
{
    return _menuScale;
}

- (void)setMenuScale:(CGFloat)menuScale
{
    if (!isfinite(menuScale))
        return;
    _menuScale = MAX(0.7f, MIN(1.3f, menuScale));
    [self setNeedsLayout];
}

- (CGFloat)rowHeight
{
    if (_detailedRows)
        return 56.0f;
    if ([self usesGlassRows])
        return MAX(40.0f, ceil(OGPlatformFontLineHeight(TGSystemFontOfSize(17))) + 22.0f);
    return _style == TGMessageContextMenuStyleAndroid ? 50.0f : TGMessageMenuRowHeight;
}

- (CGFloat)androidCardHeightForAvailableHeight:(CGFloat)availableHeight reactionHeight:(CGFloat)reactionHeight
{
    CGFloat rowsHeight = [self rowsContentHeight];
    CGFloat toolsHeight = _toolbarActions.count == 0 ? 0 : 52;
    CGFloat toolsGap = toolsHeight > 0 && rowsHeight > 0 ? 8 : 0;
    CGFloat reactionGap = reactionHeight > 0 ? 14 : 0;
    return MIN(rowsHeight, MAX(rowsHeight > 0 ? [self rowHeight] : 0, availableHeight - reactionHeight - reactionGap - toolsHeight - toolsGap));
}

- (CGFloat)androidStackHeightForAvailableHeight:(CGFloat)availableHeight reactionHeight:(CGFloat)reactionHeight
{
    CGFloat rowsHeight = [self rowsContentHeight];
    CGFloat toolsHeight = _toolbarActions.count == 0 ? 0 : 52;
    CGFloat toolsGap = toolsHeight > 0 && rowsHeight > 0 ? 8 : 0;
    CGFloat reactionGap = reactionHeight > 0 ? 14 : 0;
    return reactionHeight + reactionGap + [self androidCardHeightForAvailableHeight:availableHeight reactionHeight:reactionHeight] + toolsGap + toolsHeight;
}

- (CGFloat)requiredHeightBelowSourceInBounds:(CGRect)bounds
{
    if (_style != TGMessageContextMenuStyleAndroid)
        return 0.0f;
    CGFloat scale = _menuScale * [TGMessageContextMenu screenScaleForStyle:_style];
    CGFloat height = bounds.size.height / scale;
    CGFloat top = MAX(12, self.contentInsets.top + 6) / scale;
    CGFloat bottom = height - MAX(12, self.contentInsets.bottom + 6) / scale;
    CGFloat reactionHeight = _reactionBar.hidden ? 0 : TGMessageMenuReactionItemSize + TGMessageMenuReactionInset * 2;
    return ([self androidStackHeightForAvailableHeight:MAX(0, bottom - top) reactionHeight:reactionHeight] - 2.0f) * scale;
}

- (void)updateSourceRect:(CGRect)sourceRect
{
    _sourceRect = sourceRect;
    [self setNeedsLayout];
}

- (CGFloat)rowsContentHeight
{
    if ([self usesGlassRows])
        return _rowButtons.count * [self rowHeight] + (_separators.count + 1) * 20.0f;
    return _rowButtons.count * [self rowHeight] + _separators.count * TGMessageMenuSectionSpacing;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    if (_dismissing && _presented)
        return;
    _backgroundView.frame = self.bounds;
    _backgroundTint.frame = self.bounds;
    _stack.frame = self.bounds;
    _backdrop.frame = self.bounds;
    _backgroundView.hidden = self.previewMode;
    _backgroundTint.hidden = self.previewMode;
    _backdrop.hidden = self.previewMode;
    UIView *anchor = _anchorButton;
    if (anchor != nil && anchor != self.window)
        _sourceRect = [anchor convertRect:anchor.bounds toView:self];
    CGFloat scale = anchor != nil ? TGChatActionsMenuScale : _menuScale * [TGMessageContextMenu screenScaleForStyle:_style];
    CGFloat width = self.bounds.size.width / scale;
    CGFloat height = self.bounds.size.height / scale;
    _contents.transform = CGAffineTransformIdentity;
    _contents.bounds = CGRectMake(0, 0, width, height);
    _contents.center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    _contents.transform = CGAffineTransformMakeScale(scale, scale);
    CGRect sourceRect = CGRectApplyAffineTransform(_sourceRect, CGAffineTransformMakeScale(1.0f / scale, 1.0f / scale));
    CGFloat top = MAX(12, self.contentInsets.top + 6) / scale;
    CGFloat bottom = height - MAX(12, self.contentInsets.bottom + 6) / scale;
    CGFloat availableHeight = MAX(0, bottom - top);
    CGFloat sideInset = 12.0f;
    bool android = _style == TGMessageContextMenuStyleAndroid;
    CGFloat cardWidth = MIN(250, width - sideInset * 2);
    if (android)
    {
        CGFloat titleWidth = 0.0f;
        for (UIButton *button in _rowButtons)
        {
            UIView *accessoryView = [self accessoryViewForButton:button];
            titleWidth = MAX(titleWidth, CGCeil([[button titleForState:UIControlStateNormal] sizeWithFont:button.titleLabel.font].width) + (accessoryView != nil ? accessoryView.bounds.size.width + 8.0f : 0.0f));
        }
        cardWidth = MIN(width - sideInset * 2, MIN(280.0f, MAX(200.0f, 16.0f + 28.0f + 20.0f + titleWidth + 16.0f)));
    }
    else if (anchor == nil)
    {
        UIFont *titleFont = TGSystemFontOfSize(17);
        UIFont *infoFont = TGSystemFontOfSize(14);
        CGFloat titleWidth = 0.0f;
        NSMutableArray *candidates = [[NSMutableArray alloc] init];
        for (NSArray *section in _mainSections)
            [candidates addObjectsFromArray:section];
        if (_moreActions != nil)
            [candidates addObjectsFromArray:_moreActions];
        for (NSDictionary *action in candidates)
        {
            UIView *accessoryView = [_accessoryViews objectForKey:action[@"action"]];
            UIFont *font = [action[@"disabled"] boolValue] ? infoFont : titleFont;
            titleWidth = MAX(titleWidth, CGCeil([action[@"title"] sizeWithFont:font].width) + (accessoryView != nil ? accessoryView.bounds.size.width + 8.0f : 0.0f));
        }
        cardWidth = MIN(width - sideInset * 2, MIN(280.0f, MAX(220.0f, 14.0f + 28.0f + 14.0f + titleWidth + 16.0f)));
        if (_telegramDesign)
            cardWidth = MIN(width - sideInset * 2, MIN(290.0f, MAX(230.0f, 10.0f + 12.0f + 28.0f + 12.0f + titleWidth + 12.0f + 10.0f)));
    }
    
    CGFloat maximumReactionWidth = MIN(320, width - sideInset * 2);
    NSUInteger columns = MAX((NSUInteger)1, (NSUInteger)((maximumReactionWidth - TGMessageMenuReactionInset * 2) / TGMessageMenuReactionItemSize));
    NSUInteger collapsedCapacity = MIN(TGMessageMenuCollapsedReactionLimit, columns);
    if (collapsedCapacity != _collapsedReactionCapacity)
    {
        _collapsedReactionCapacity = collapsedCapacity;
        if (_reactions != nil)
            [self rebuildReactions];
    }
    NSUInteger buttons = 0;
    for (UIView *view in _reactionBar.subviews)
        if ([view isKindOfClass:[UIButton class]])
            buttons++;
    bool reactionsPending = _reactions == nil;
    CGFloat reactionWidth = _expanded ? maximumReactionWidth : MIN(maximumReactionWidth, reactionsPending ? 180.0f : buttons * TGMessageMenuReactionItemSize + TGMessageMenuReactionInset * 2);
    NSUInteger rowsCount = _expanded ? (NSUInteger)ceil((CGFloat)buttons / columns) : 1;
    CGFloat reactionContentHeight = rowsCount * TGMessageMenuReactionItemSize + TGMessageMenuReactionInset * 2;
    CGFloat reactionHeight = (_reactionBar.hidden || buttons == 0) ? 0 : (_expanded ? MIN(reactionContentHeight, MAX(TGMessageMenuReactionItemSize + TGMessageMenuReactionInset * 2, availableHeight * 0.35f)) : TGMessageMenuReactionItemSize + TGMessageMenuReactionInset * 2);
    CGFloat reactionGap = reactionHeight > 0 ? (android ? 14 : 8) : 0;
    
    CGFloat rowsHeight = [self rowsContentHeight];
    CGFloat toolsHeight = _toolbarActions.count == 0 ? 0 : 52;
    CGFloat toolsGap = toolsHeight > 0 && rowsHeight > 0 ? 8 : 0;
    CGFloat cardHeight = MIN(rowsHeight, MAX(rowsHeight > 0 ? [self rowHeight] : 0, availableHeight - reactionHeight - reactionGap - toolsHeight - toolsGap));
    CGFloat menuGap = cardHeight > 0 ? 8 : 0;
    CGFloat previewHeight = (self.previewMode || _preview == nil) ? 0 : sourceRect.size.height;
    bool outgoing = CGRectGetMidX(sourceRect) > width / 2;
    
    CGFloat reactionX = 0.0f;
    CGFloat reactionY = 0.0f;
    CGFloat previewY = sourceRect.origin.y;
    CGFloat cardX = 0.0f;
    CGFloat cardY = 0.0f;
    if (anchor != nil)
    {
        CGFloat left = MAX(sideInset, self.contentInsets.left + 6.0f) / scale;
        CGFloat right = width - MAX(sideInset, self.contentInsets.right + 6.0f) / scale;
        CGFloat naturalWidth = 220.0f;
        for (UIButton *row in _rowButtons)
            naturalWidth = MAX(naturalWidth, ceil([row.currentTitle sizeWithFont:row.titleLabel.font].width) + 78.0f);
        cardWidth = MIN(_detailedRows ? 336.0f : MIN(240.0f, naturalWidth), MAX(0.0f, right - left));
        CGFloat origin = _detailedRows ? CGRectGetMidX(sourceRect) - cardWidth / 2 : CGRectGetMaxX(sourceRect) - cardWidth;
        cardX = MAX(left, MIN(right - cardWidth, origin));
        cardY = MAX(top, CGRectGetMaxY(sourceRect) + 6.0f / scale);
        if (_detailedRows && bottom - cardY < MIN(rowsHeight, 3 * [self rowHeight]) && sourceRect.origin.y - top > bottom - cardY)
        {
            cardHeight = MIN(rowsHeight, MAX(0.0f, sourceRect.origin.y - top - 6.0f / scale));
            cardY = sourceRect.origin.y - cardHeight - 6.0f / scale;
        }
        else
            cardHeight = MIN(rowsHeight, MAX(0.0f, bottom - cardY));
    }
    else if (android)
    {
        cardHeight = [self androidCardHeightForAvailableHeight:availableHeight reactionHeight:reactionHeight];
        CGFloat stackHeight = [self androidStackHeightForAvailableHeight:availableHeight reactionHeight:reactionHeight];
        CGFloat stackTop = CGRectGetMaxY(sourceRect) - 2.0f;
        if (self.previewMode)
            stackTop = top;
        else if (stackTop + stackHeight > bottom)
        {
            CGFloat aboveTop = sourceRect.origin.y + 2.0f - stackHeight;
            stackTop = aboveTop >= top ? aboveTop : bottom - stackHeight;
        }
        stackTop = MAX(top, MIN(stackTop, bottom - stackHeight));
        reactionY = stackTop;
        cardY = stackTop + reactionHeight + reactionGap;
        
        reactionX = outgoing ? CGRectGetMaxX(sourceRect) - 8.0f - reactionWidth : sourceRect.origin.x + 8.0f;
        if (self.previewMode)
            reactionX = sideInset;
        reactionX = MAX(sideInset, MIN(reactionX, width - reactionWidth - sideInset));
        cardX = (outgoing && !self.previewMode) ? reactionX + reactionWidth - cardWidth : reactionX;
        cardX = MAX(sideInset, MIN(cardX, width - cardWidth - sideInset));
        
        bool showTail = reactionHeight > 0 && !_expanded;
        _tailLarge.hidden = !showTail;
        _tailSmall.hidden = !showTail;
        if (showTail)
        {
            CGFloat tailX = reactionX + reactionWidth - 40.0f;
            _tailLarge.frame = CGRectMake(tailX - 6.0f, reactionY + reactionHeight - 4.0f, 12.0f, 12.0f);
            _tailLarge.layer.cornerRadius = 6.0f;
            _tailSmall.frame = CGRectMake(tailX + 6.0f, reactionY + reactionHeight + 9.0f, 6.0f, 6.0f);
            _tailSmall.layer.cornerRadius = 3.0f;
        }
    }
    else
    {
        _outgoingLayout = outgoing;
        if (!_submenuVisible)
            _scrollLayout = _stack != nil && !self.previewMode && reactionHeight + reactionGap + previewHeight + (rowsHeight > 0 ? 8 : 0) + rowsHeight > availableHeight + 0.5f;
        if (_submenuVisible)
        {
            reactionY = _mainReactionY;
            previewY = _mainPreviewY;
            previewHeight = _mainPreviewHeight;
            cardY = _mainCardY;
            cardHeight = _scrollLayout ? rowsHeight : MIN(rowsHeight, MAX([self rowHeight], bottom - cardY));
        }
        else if (_scrollLayout)
        {
            cardHeight = rowsHeight;
            menuGap = rowsHeight > 0 ? 8 : 0;
            reactionY = top;
            previewY = top + reactionHeight + reactionGap;
            cardY = previewY + previewHeight + menuGap;
            _mainReactionY = reactionY;
            _mainPreviewY = previewY;
            _mainPreviewHeight = previewHeight;
            _mainCardY = cardY;
        }
        else
        {
            CGFloat minimumPreviewHeight = MIN(previewHeight, TGMessageMenuIOSMinimumPreviewHeight);
            CGFloat minimumCardHeight = MIN(rowsHeight, [self rowHeight] * 3.0f);
            cardHeight = MIN(rowsHeight, MAX(minimumCardHeight, availableHeight - reactionHeight - reactionGap - menuGap - minimumPreviewHeight));
            previewHeight = MAX(0, MIN(previewHeight, availableHeight - reactionHeight - reactionGap - menuGap - cardHeight));
            CGFloat totalHeight = reactionHeight + reactionGap + previewHeight + menuGap + cardHeight;
            CGFloat stackTop = CGRectGetMaxY(sourceRect) - previewHeight - reactionHeight - reactionGap;
            stackTop = MAX(top, MIN(stackTop, bottom - totalHeight));
            reactionY = stackTop;
            previewY = stackTop + reactionHeight + reactionGap;
            cardY = previewY + previewHeight + menuGap;
            _mainReactionY = reactionY;
            _mainPreviewY = previewY;
            _mainPreviewHeight = previewHeight;
            _mainCardY = cardY;
        }
        cardX = outgoing ? CGRectGetMaxX(sourceRect) - cardWidth : sourceRect.origin.x;
        cardX = MAX(sideInset, MIN(cardX, width - cardWidth - sideInset));
        reactionX = outgoing ? CGRectGetMaxX(sourceRect) - reactionWidth : sourceRect.origin.x;
        reactionX = MAX(sideInset, MIN(reactionX, width - reactionWidth - sideInset));
        if (!self.previewMode)
        {
            _cardShadow.layer.anchorPoint = CGPointMake(outgoing ? 1.0f : 0.0f, 0.0f);
            _card.layer.anchorPoint = CGPointZero;
            _reactionBar.layer.anchorPoint = CGPointMake(outgoing ? 1.0f : 0.0f, 0.5f);
            _reactionShadow.layer.anchorPoint = _reactionBar.layer.anchorPoint;
        }
    }
    
    _reactionBar.frame = CGRectMake(reactionX, reactionY, reactionWidth, reactionHeight);
    _reactionBar.layer.cornerRadius = _expanded ? 20 : reactionHeight / 2.0f;
    if (_reactionShadow != nil)
    {
        _reactionShadow.frame = _reactionBar.frame;
        _reactionShadow.layer.cornerRadius = _reactionBar.layer.cornerRadius;
        _reactionShadow.hidden = _reactionBar.hidden || reactionHeight <= FLT_EPSILON || self.previewMode;
        if (!_reactionShadow.hidden)
            TGMessageContextMenuApplyShadow(_reactionShadow, _reactionShadow.layer.cornerRadius);
        if (_reactionGlassClip != nil)
        {
            _reactionGlassClip.frame = _reactionShadow.bounds;
            _reactionGlassClip.layer.cornerRadius = _reactionShadow.layer.cornerRadius;
            _reactionGlass.frame = _reactionGlassClip.bounds;
            _reactionGlass.cornerRadius = _reactionShadow.layer.cornerRadius;
        }
    }
    if (_stack != nil)
    {
        bool scrolling = _scrollLayout && anchor == nil && !android;
        CGFloat contentHeight = scrolling ? MAX(height, cardY + cardHeight + (height - bottom)) : height;
        _contents.bounds = CGRectMake(0, 0, width, contentHeight);
        _contents.center = CGPointMake(CGRectGetMidX(self.bounds), contentHeight * scale / 2.0f);
        CGSize contentSize = CGSizeMake(self.bounds.size.width, scrolling ? CGCeil(contentHeight * scale) : self.bounds.size.height);
        _stack.contentSize = contentSize;
        _stack.scrollEnabled = scrolling;
        _stack.alwaysBounceVertical = scrolling;
        _backdrop.frame = CGRectMake(0, 0, contentSize.width, contentSize.height);
        CGFloat maximumOffset = MAX(0, contentSize.height - self.bounds.size.height);
        CGFloat offset = _stack.contentOffset.y;
        if (!_presented || (fabs(offset - _stackMaximumOffset) < 1.0f && !_stack.dragging && !_stack.decelerating))
            offset = maximumOffset;
        else
            offset = MAX(0, MIN(offset, maximumOffset));
        _stackMaximumOffset = maximumOffset;
        if (fabs(offset - _stack.contentOffset.y) > 0.1f)
            _stack.contentOffset = CGPointMake(0, offset);
    }
    if (_preview != nil)
    {
        CGFloat imageHeight = _preview.image.size.height;
        _preview.frame = CGRectMake(_sourceRect.origin.x, previewY * scale, _sourceRect.size.width, previewHeight * scale);
        _preview.contentMode = previewHeight * scale + 0.5f >= imageHeight ? UIViewContentModeScaleToFill : UIViewContentModeBottom;
        _preview.clipsToBounds = true;
        _preview.hidden = previewHeight <= FLT_EPSILON;
    }
    if (_telegramDesign)
    {
        _card.layer.cornerRadius = MIN(30.0f, cardHeight / 2);
        _actionGlass.cornerRadius = _card.layer.cornerRadius;
    }
    if (anchor != nil)
    {
        _card.layer.cornerRadius = MIN(30.0f, cardHeight / 2);
        _actionGlass.cornerRadius = _card.layer.cornerRadius;
        _cardShadow.layer.anchorPoint = CGPointMake(MAX(0, MIN(1, (CGRectGetMidX(sourceRect) - cardX) / MAX(1, cardWidth))), cardY < sourceRect.origin.y ? 1 : 0);
    }
    _cardShadow.frame = CGRectMake(cardX, cardY, cardWidth, cardHeight);
    TGMessageContextMenuApplyShadow(_cardShadow, _card.layer.cornerRadius);
    _cardShadow.hidden = cardHeight <= FLT_EPSILON;
    _card.frame = _cardShadow.bounds;
    _actionGlass.frame = _card.bounds;
    _rows.frame = _card.bounds;
    _rows.contentSize = CGSizeMake(cardWidth, rowsHeight);
    _rows.scrollEnabled = rowsHeight > cardHeight + 0.5f;
    if (anchor != nil)
    {
        _rows.delaysContentTouches = _rows.scrollEnabled;
        if (_rows.contentOffset.y > MAX(0, rowsHeight - cardHeight) && !_rows.dragging)
            _rows.contentOffset = CGPointMake(0, MAX(0, rowsHeight - cardHeight));
    }
    
    if (_toolbarShadow != nil)
    {
        _toolbarShadow.frame = CGRectMake(cardX, cardY + cardHeight + toolsGap, cardWidth, toolsHeight);
        TGMessageContextMenuApplyShadow(_toolbarShadow, _toolbar.layer.cornerRadius);
        _toolbarShadow.hidden = toolsHeight <= FLT_EPSILON;
        _toolbar.frame = _toolbarShadow.bounds;
        NSUInteger toolIndex = 0;
        CGFloat toolInset = 14.0f;
        CGFloat toolWidth = _toolbarActions.count == 0 ? 0 : (cardWidth - toolInset * 2.0f) / _toolbarActions.count;
        for (UIView *view in _toolbar.subviews)
        {
            CGFloat centerX = toolInset + toolWidth * (toolIndex++ + 0.5f);
            view.frame = CGRectMake(CGFloor(centerX - toolWidth / 2.0f), 0, CGFloor(toolWidth), toolsHeight);
        }
    }
    
    CGFloat rowHeight = [self rowHeight];
    bool glassRows = [self usesGlassRows];
    CGFloat rowY = glassRows ? 10 : 0;
    NSUInteger buttonIndex = 0;
    for (NSUInteger section = 0; section < _sections.count; section++)
    {
        if (section != 0)
        {
            UIView *separator = _separators[section - 1];
            CGFloat gap = glassRows ? 20 : TGMessageMenuSectionSpacing;
            CGFloat inset = glassRows ? 18 : (android ? 0 : 14);
            CGFloat line = glassRows ? 1 : TGScreenPixel;
            separator.frame = CGRectMake(inset, rowY + CGFloor((gap - line) / 2), MAX(0, cardWidth - 2 * inset), line);
            rowY += gap;
        }
        for (NSUInteger i = 0; i < [_sections[section] count]; i++)
        {
            UIButton *button = _rowButtons[buttonIndex++];
            CGFloat inset = glassRows ? 10 : 0;
            CGFloat buttonWidth = MAX(0, cardWidth - 2 * inset);
            button.frame = CGRectMake(inset, rowY, buttonWidth, rowHeight);
            if (_detailedRows)
            {
                [button viewWithTag:1].frame = CGRectMake(14, 29, MAX(0, buttonWidth - 28), 19);
                CGFloat trailing = button.contentEdgeInsets.right - 20;
                CGFloat titleHeight = rowHeight - button.contentEdgeInsets.bottom;
                UIView *badge = [button viewWithTag:3];
                if (badge) {
                    badge.center = CGPointMake(buttonWidth - trailing - 14 + badge.bounds.size.width / 2, CGFloor(titleHeight / 2));
                    trailing -= badge.bounds.size.width + 6;
                }
                [button viewWithTag:2].frame = CGRectMake(buttonWidth - trailing - 14, 0, trailing, titleHeight);
            }
            UIView *accessoryView = [self accessoryViewForButton:button];
            if (accessoryView != nil)
            {
                CGSize accessorySize = accessoryView.bounds.size;
                CGFloat iconX = anchor == nil ? buttonWidth - (glassRows ? 12.0f : 14.0f) - accessorySize.width : 26.0f - accessorySize.width / 2;
                accessoryView.frame = CGRectMake(iconX, CGFloor((rowHeight - accessorySize.height) / 2.0f), accessorySize.width, accessorySize.height);
            }
            rowY += rowHeight;
        }
    }
    
    NSUInteger index = 0;
    CGFloat step = _expanded ? (reactionWidth - TGMessageMenuReactionInset * 2) / columns : TGMessageMenuReactionItemSize;
    for (UIView *view in _reactionBar.subviews)
    {
        if (![view isKindOfClass:[UIButton class]])
            continue;
        if (reactionsPending)
        {
            view.frame = CGRectMake(0, 0, reactionWidth, reactionHeight);
            continue;
        }
        NSUInteger column = _expanded ? index % columns : index;
        NSUInteger row = _expanded ? index / columns : 0;
        CGFloat itemX = TGMessageMenuReactionInset + column * step + CGFloor((step - TGMessageMenuReactionItemSize) / 2.0f);
        view.frame = CGRectMake(itemX + 2.0f, TGMessageMenuReactionInset + row * TGMessageMenuReactionItemSize + 2.0f, TGMessageMenuReactionItemSize - 4.0f, TGMessageMenuReactionItemSize - 4.0f);
        index++;
    }
    _reactionBar.contentSize = CGSizeMake(reactionWidth, reactionContentHeight);
}

- (void)presentBelowButton:(UIButton *)button
{
    if (button.window == nil)
        return;
    _anchorButton = button;
    [self presentBelowRect:[button convertRect:button.bounds toView:button.window] inWindow:button.window];
}

- (void)presentBelowRect:(CGRect)rect inWindow:(UIWindow *)window
{
    if (window == nil)
        return;
    _sourceRect = rect;
    if (!_anchorButton)
        _anchorButton = window;
    if (_telegramDesign)
    {
        _telegramDesign = false;
        [_actionGlass removeFromSuperview];
        _actionGlass = nil;
        _card.backgroundColor = _surfaceColor;
    }
    TGPresentationPallete *palette = TGPresentation.current.pallete;
    _backgroundTint.backgroundColor = [UIColor colorWithWhite:0 alpha:palette.isDark ? 0.18f : 0.09f];
    _card.layer.cornerRadius = 30;
    _rows.showsVerticalScrollIndicator = true;
    _rows.alwaysBounceVertical = false;
    if ([TGPresentation currentStyle])
    {
        _actionGlass = [[OGCurrentGlassView alloc] init];
        _actionGlass.userInteractionEnabled = false;
        [TGCurrentStyle configureGlassView:_actionGlass dark:palette.isDark];
        _actionGlass.tint = OGCurrentGlassTintPanel;
        _card.backgroundColor = [UIColor clearColor];
        [_card insertSubview:_actionGlass belowSubview:_rows];
        _textColor = palette.collectionMenuTextColor;
    }
    _separatorColor = [_textColor colorWithAlphaComponent:0.12f];
    _selectionColor = [_textColor colorWithAlphaComponent:palette.isDark ? 0.14f : 0.09f];
    _accessoryViews = [NSMutableDictionary dictionary];
    NSMutableArray *sections = [NSMutableArray array];
    NSMutableArray *group = [NSMutableArray array];
    for (NSArray *section in _sections)
    {
        for (NSDictionary *action in section)
        {
            NSString *name = action[@"action"];
            if (group.count && ([name isEqualToString:@"saved"] || [name isEqualToString:@"ghost"] || [action[@"destructive"] boolValue]))
            {
                [sections addObject:group];
                group = [NSMutableArray array];
            }
            [group addObject:action];
            UIImageView *icon = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 24, 24)];
            icon.contentMode = UIViewContentModeScaleAspectFit;
            UIColor *iconColor = [action[@"destructive"] boolValue] ? _destructiveColor : _textColor;
            icon.image = TGChatActionIconAvailable(name) ? TGChatActionIcon(name, iconColor) : TGMessageMenuIcon(name, iconColor);
            _accessoryViews[name] = icon;
        }
    }
    if (group.count)
        [sections addObject:group];
    _sections = sections;
    _mainSections = sections;
    [self rebuildRows];
    [self presentInView:window];
}

- (void)setAnchoredActions:(NSArray *)actions
{
    _pendingActions = nil;
    if (_dismissing || !_anchorButton || (_detailedRows && [_sections.firstObject isEqual:actions]))
        return;
    _pendingActions = [actions copy];
    for (UIButton *button in _rowButtons)
        if (button.tracking)
            return;
    [self finishAnchoredTouch];
}

- (void)finishAnchoredTouch
{
    if (!_pendingActions || _dismissing)
        return;
    _detailedRows = true;
    _sections = _mainSections = @[_pendingActions];
    _pendingActions = nil;
    [_accessoryViews removeAllObjects];
    [self rebuildRows];
    [self layoutIfNeeded];
}

- (void)prepareMoreSubmenu
{
    if (_moreActions != nil)
        return;
    NSMutableArray *more = [[NSMutableArray alloc] init];
    NSMutableArray *sections = [[NSMutableArray alloc] init];
    NSUInteger moreSection = NSNotFound;
    for (NSArray *section in _mainSections)
    {
        NSMutableArray *kept = [[NSMutableArray alloc] init];
        for (NSDictionary *action in section)
        {
            if (TGMessageMenuIsInfoAction(action) || TGMessageMenuIsPrimaryAction(action))
                [kept addObject:action];
            else
            {
                if (moreSection == NSNotFound)
                    moreSection = sections.count;
                [more addObject:action];
            }
        }
        [sections addObject:kept];
    }
    if (more.count < 2)
        return;
    NSMutableArray *target = sections[moreSection];
    NSUInteger insertIndex = target.count;
    for (NSUInteger index = 0; index < target.count; index++)
    {
        NSDictionary *action = target[index];
        NSString *name = action[@"action"];
        if ([action[@"destructive"] boolValue] || [name isEqualToString:@"report"] || [name isEqualToString:@"ban"] || [name isEqualToString:@"moderate"] || [name isEqualToString:@"delete"])
        {
            insertIndex = index;
            break;
        }
    }
    [target insertObject:@{@"action": TGMessageMenuMoreAction, @"title": TGLocalized(@"Common.More")} atIndex:insertIndex];
    NSMutableArray *filtered = [[NSMutableArray alloc] init];
    for (NSArray *section in sections)
    {
        if (section.count != 0)
            [filtered addObject:section];
    }
    _moreActions = more;
    _mainSections = filtered;
    _sections = filtered;
    if (_accessoryViews == nil)
        _accessoryViews = [[NSMutableDictionary alloc] init];
    UIImageView *chevron = [[UIImageView alloc] initWithImage:TGMessageMenuIcon(@"chevron", [_textColor colorWithAlphaComponent:0.45f])];
    chevron.frame = CGRectMake(0.0f, 0.0f, 18.0f, 28.0f);
    chevron.contentMode = UIViewContentModeCenter;
    chevron.userInteractionEnabled = false;
    [_accessoryViews setObject:chevron forKey:TGMessageMenuMoreAction];
    [self rebuildRows];
}

- (void)setSubmenuVisible:(bool)visible
{
    if (_submenuVisible == visible || _dismissing || _moreActions == nil)
        return;
    [self setTrackedButton:nil];
    _submenuVisible = visible;
    UIScrollView *previousRows = _rows;
    CGRect previousShadowBounds = _cardShadow.layer.bounds;
    CGRect previousCardBounds = _card.layer.bounds;
    _rows = [[UIScrollView alloc] init];
    _rows.showsVerticalScrollIndicator = false;
    _rows.showsHorizontalScrollIndicator = false;
    [_card addSubview:_rows];
    _sections = visible ? @[@[@{@"action": TGMessageMenuBackAction, @"title": TGLocalized(@"Common.Back")}], _moreActions] : _mainSections;
    [self rebuildRows];
    [self setNeedsLayout];
    [self layoutIfNeeded];
    previousRows.userInteractionEnabled = false;
    CGFloat shift = _card.bounds.size.width * (visible ? 1.0f : -1.0f);
    CGPoint previousPosition = previousRows.layer.position;
    CGPoint previousTarget = CGPointMake(previousPosition.x - shift, previousPosition.y);
    previousRows.layer.position = previousTarget;
    previousRows.layer.opacity = 0.0f;
    TGMessageMenuAnimateSpring(previousRows.layer, @"position", [NSValue valueWithCGPoint:previousPosition], [NSValue valueWithCGPoint:previousTarget], 1.0f, 0.36, 0.0);
    TGMessageMenuAnimateCurve(previousRows.layer, @"opacity", @1.0f, @0.0f, 0.22, TGMessageMenuDecelerateTiming(), 0.0);
    CGPoint position = _rows.layer.position;
    TGMessageMenuAnimateSpring(_rows.layer, @"position", [NSValue valueWithCGPoint:CGPointMake(position.x + shift, position.y)], [NSValue valueWithCGPoint:position], 1.0f, 0.36, 0.0);
    TGMessageMenuAnimateCurve(_rows.layer, @"opacity", @0.0f, @1.0f, 0.22, TGMessageMenuDecelerateTiming(), 0.0);
    TGMessageMenuAnimateSpring(_cardShadow.layer, @"bounds", [NSValue valueWithCGRect:previousShadowBounds], [NSValue valueWithCGRect:_cardShadow.layer.bounds], 0.86f, 0.36, 0.0);
    TGMessageMenuAnimateSpring(_card.layer, @"bounds", [NSValue valueWithCGRect:previousCardBounds], [NSValue valueWithCGRect:_card.layer.bounds], 0.86f, 0.36, 0.0);
    [previousRows performSelector:@selector(removeFromSuperview) withObject:nil afterDelay:0.45];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, _rowButtons.count != 0 ? (id)_rowButtons[0] : _card);
}

- (CGPoint)previewSourcePosition
{
    CGSize size = _preview.layer.bounds.size;
    CGRect sourceRect = _preview.superview != nil && _preview.superview != self ? [self convertRect:_sourceRect toView:_preview.superview] : _sourceRect;
    return CGPointMake(CGRectGetMinX(sourceRect) + size.width * _preview.layer.anchorPoint.x, CGRectGetMaxY(sourceRect) - size.height * (1.0f - _preview.layer.anchorPoint.y));
}

- (void)animateAppearance
{
    CAMediaTimingFunction *decelerate = TGMessageMenuDecelerateTiming();
    TGMessageMenuAnimateCurve(_backgroundView.layer, @"opacity", @0.0f, @1.0f, 0.24, decelerate, 0.0);
    TGMessageMenuAnimateCurve(_backgroundTint.layer, @"opacity", @0.0f, @1.0f, 0.24, decelerate, 0.0);
    if (_preview != nil && !_preview.hidden)
    {
        CGPoint target = _preview.layer.position;
        CGPoint origin = [self previewSourcePosition];
        if (fabs(target.x - origin.x) > 0.5f || fabs(target.y - origin.y) > 0.5f)
            TGMessageMenuAnimateSpring(_preview.layer, @"position", [NSValue valueWithCGPoint:origin], [NSValue valueWithCGPoint:target], 0.8f, 0.42, 0.0);
        TGMessageMenuAnimateSpring(_preview.layer, @"transform.scale", @0.97f, @1.0f, 0.55f, 0.36, 0.0);
    }
    if (!_cardShadow.hidden)
    {
        TGMessageMenuAnimateSpring(_cardShadow.layer, @"transform.scale", @0.25f, @1.0f, 0.72f, 0.42, 0.02);
        TGMessageMenuAnimateCurve(_cardShadow.layer, @"opacity", @0.0f, @1.0f, 0.16, decelerate, 0.02);
    }
    if (_reactions != nil)
        [self animateReactionsAppearanceFromWidth:0.0f];
    else if (!_reactionBar.hidden)
    {
        TGMessageMenuAnimateCurve(_reactionBar.layer, @"opacity", @0.0f, @1.0f, 0.18, decelerate, 0.0);
        TGMessageMenuAnimateCurve(_reactionShadow.layer, @"opacity", @0.0f, @1.0f, 0.18, decelerate, 0.0);
    }
}

- (void)animateReactionsAppearanceFromWidth:(CGFloat)previousWidth
{
    if (_reactionsAppeared || !_presented || _dismissing || _reactionBar.hidden || _reactionBar.bounds.size.height <= FLT_EPSILON)
        return;
    _reactionsAppeared = true;
    CGRect bounds = _reactionBar.layer.bounds;
    CGFloat collapsedWidth = previousWidth > FLT_EPSILON ? previousWidth : MIN(bounds.size.width, bounds.size.height);
    TGMessageMenuAnimateSpring(_reactionBar.layer, @"bounds", [NSValue valueWithCGRect:CGRectMake(bounds.origin.x, bounds.origin.y, collapsedWidth, bounds.size.height)], [NSValue valueWithCGRect:bounds], 0.78f, 0.42, 0.0);
    if (previousWidth <= FLT_EPSILON)
        TGMessageMenuAnimateCurve(_reactionBar.layer, @"opacity", @0.0f, @1.0f, 0.12, TGMessageMenuDecelerateTiming(), 0.0);
    if (_reactionShadow != nil)
    {
        CGRect shadowBounds = _reactionShadow.layer.bounds;
        TGMessageMenuAnimateSpring(_reactionShadow.layer, @"bounds", [NSValue valueWithCGRect:CGRectMake(shadowBounds.origin.x, shadowBounds.origin.y, collapsedWidth, shadowBounds.size.height)], [NSValue valueWithCGRect:shadowBounds], 0.78f, 0.42, 0.0);
        if (previousWidth <= FLT_EPSILON)
            TGMessageMenuAnimateCurve(_reactionShadow.layer, @"opacity", @0.0f, @1.0f, 0.2, TGMessageMenuDecelerateTiming(), 0.12);
    }
    if (_reactionGlassClip != nil)
    {
        CGRect clipBounds = _reactionGlassClip.layer.bounds;
        TGMessageMenuAnimateSpring(_reactionGlassClip.layer, @"bounds", [NSValue valueWithCGRect:CGRectMake(clipBounds.origin.x, clipBounds.origin.y, collapsedWidth, clipBounds.size.height)], [NSValue valueWithCGRect:clipBounds], 0.78f, 0.42, 0.0);
    }
    NSMutableArray *buttons = [[NSMutableArray alloc] init];
    for (UIView *view in _reactionBar.subviews)
    {
        if ([view isKindOfClass:[UIButton class]])
            [buttons addObject:view];
    }
    NSUInteger count = buttons.count;
    for (NSUInteger index = 0; index < count; index++)
    {
        NSUInteger order = _outgoingLayout ? count - 1 - index : index;
        TGMessageMenuAnimateSpring(((UIView *)buttons[index]).layer, @"transform.scale", @0.01f, @1.0f, 0.6f, 0.38, 0.05 + 0.022 * order);
    }
}

- (void)animateLayer:(CALayer *)layer keyPath:(NSString *)keyPath toValue:(id)value duration:(NSTimeInterval)duration timing:(CAMediaTimingFunction *)timing
{
    if (layer == nil)
        return;
    CALayer *presentationLayer = (CALayer *)layer.presentationLayer;
    id from = [(presentationLayer != nil ? presentationLayer : layer) valueForKeyPath:keyPath];
    [layer removeAnimationForKey:keyPath];
    [layer setValue:value forKeyPath:keyPath];
    TGMessageMenuAnimateCurve(layer, keyPath, from, value, duration, timing, 0.0);
}

- (void)animateDismissal
{
    self.userInteractionEnabled = false;
    if (_stack.scrollEnabled)
        [_stack setContentOffset:_stack.contentOffset animated:false];
    CAMediaTimingFunction *easeInOut = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    CAMediaTimingFunction *easeIn = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
    [self animateLayer:_backgroundView.layer keyPath:@"opacity" toValue:@0.0f duration:TGMessageMenuIOSDismissDuration timing:easeInOut];
    [self animateLayer:_backgroundTint.layer keyPath:@"opacity" toValue:@0.0f duration:TGMessageMenuIOSDismissDuration timing:easeInOut];
    if (_preview != nil && !_preview.hidden)
    {
        [self animateLayer:_preview.layer keyPath:@"position" toValue:[NSValue valueWithCGPoint:[self previewSourcePosition]] duration:TGMessageMenuIOSDismissDuration timing:TGMessageMenuDecelerateTiming()];
        [self animateLayer:_preview.layer keyPath:@"transform.scale" toValue:@1.0f duration:TGMessageMenuIOSDismissDuration timing:easeInOut];
    }
    for (UIView *view in [NSArray arrayWithObjects:_cardShadow, _reactionBar, _reactionShadow, nil])
    {
        [self animateLayer:view.layer keyPath:@"opacity" toValue:@0.0f duration:0.18 timing:easeIn];
        CALayer *presentationLayer = (CALayer *)view.layer.presentationLayer;
        id scale = [(presentationLayer != nil ? presentationLayer : view.layer) valueForKeyPath:@"transform.scale"];
        TGMessageMenuAnimateCurve(view.layer, @"transform.scale", scale ?: @1.0f, view == _cardShadow ? @0.4f : @0.7f, 0.22, easeIn, 0.0);
    }
}

- (void)completeDismissal
{
    void (^completion)(void) = _dismissCompletion;
    _dismissCompletion = nil;
    if (completion != nil)
        completion();
}

- (void)presentInView:(UIView *)view
{
    bool messageMenu = _anchorButton == nil && _style == TGMessageContextMenuStyleIOS;
    if (messageMenu)
        [self prepareMoreSubmenu];
    self.frame = view.bounds;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [view addSubview:self];
    [self layoutIfNeeded];
    if (messageMenu)
    {
        _presented = true;
        [self animateAppearance];
        UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _rowButtons.count != 0 ? (id)_rowButtons[0] : _card);
        return;
    }
    self.alpha = 0;
    if (_anchorButton != nil)
    {
        CAKeyframeAnimation *open = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
        open.values = @[@0.36, @0.91, @1.018, @1.0];
        open.keyTimes = @[@0, @0.5, @0.78, @1];
        open.timingFunctions = @[[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut], [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut], [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut]];
        open.duration = 0.29;
        [_cardShadow.layer addAnimation:open forKey:@"appear"];
    }
    else if (_style == TGMessageContextMenuStyleAndroid)
    {
        CABasicAnimation *slide = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
        slide.fromValue = @(-8.0f);
        slide.toValue = @(0.0f);
        slide.additive = true;
        slide.duration = 0.15;
        slide.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        [_contents.layer addAnimation:slide forKey:@"appear"];
    }
    [UIView animateWithDuration:_style == TGMessageContextMenuStyleAndroid ? 0.15 : 0.18 animations:^{ self.alpha = 1; }];
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _anchorButton != nil && _rowButtons.count != 0 ? (id)_rowButtons[0] : _card);
}

- (void)beginTrackingTouch
{
    if (_style != TGMessageContextMenuStyleIOS)
        return;
    TGApplication *application = (TGApplication *)[UIApplication sharedApplication];
    if (![application isKindOfClass:[TGApplication class]])
        return;
    _trackingMoved = false;
    _trackingStart = CGPointMake(CGFLOAT_MAX, CGFLOAT_MAX);
    __weak TGMessageContextMenu *weakSelf = self;
    application.touchTracker = ^(UITouch *touch)
    {
        __strong TGMessageContextMenu *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf trackTouch:touch];
    };
}

- (void)endTrackingTouch
{
    TGApplication *application = (TGApplication *)[UIApplication sharedApplication];
    if ([application isKindOfClass:[TGApplication class]])
        application.touchTracker = nil;
    if (_trackedButton != nil)
    {
        [self setTrackedButton:nil];
    }
}

- (UIButton *)trackableButtonAtPoint:(CGPoint)point
{
    if (!_card.hidden)
    {
        CGPoint cardPoint = [self convertPoint:point toView:_rows];
        for (UIButton *button in _rowButtons)
        {
            if (button.enabled && CGRectContainsPoint(button.frame, cardPoint) && CGRectContainsPoint(_card.bounds, [self convertPoint:point toView:_card]))
                return button;
        }
    }
    if (!_reactionBar.hidden)
    {
        CGPoint barPoint = [self convertPoint:point toView:_reactionBar];
        if (CGRectContainsPoint(_reactionBar.bounds, barPoint))
        {
            for (UIView *view in _reactionBar.subviews)
            {
                if ([view isKindOfClass:[UIButton class]] && CGRectContainsPoint(CGRectInset(view.frame, -2.0f, -TGMessageMenuReactionInset), barPoint))
                    return (UIButton *)view;
            }
        }
    }
    return nil;
}

- (void)setTrackedButton:(UIButton *)button
{
    if (_trackedButton == button)
        return;
    if (_trackedButton != nil)
    {
        if ([_rowButtons containsObject:_trackedButton])
            [self setRowButton:_trackedButton highlighted:false];
        else
            _trackedButton.transform = CGAffineTransformIdentity;
    }
    _trackedButton = button;
    if (button != nil)
    {
        if ([_rowButtons containsObject:button])
            [self setRowButton:button highlighted:true];
        else
        {
            [UIView animateWithDuration:0.12 animations:^
            {
                button.transform = CGAffineTransformMakeScale(1.25f, 1.25f);
            }];
        }
    }
}

- (void)trackTouch:(UITouch *)touch
{
    if (_dismissing || self.superview == nil)
    {
        [self endTrackingTouch];
        return;
    }
    CGPoint point = [touch locationInView:self];
    if (_trackingStart.x == CGFLOAT_MAX)
        _trackingStart = point;
    switch (touch.phase)
    {
        case UITouchPhaseMoved:
        {
            CGFloat dx = point.x - _trackingStart.x;
            CGFloat dy = point.y - _trackingStart.y;
            if (dx * dx + dy * dy > 8.0f * 8.0f)
                _trackingMoved = true;
            if (_trackingMoved)
                [self setTrackedButton:[self trackableButtonAtPoint:point]];
            break;
        }
        case UITouchPhaseEnded:
        {
            UIButton *button = _trackingMoved ? [self trackableButtonAtPoint:point] : nil;
            [self endTrackingTouch];
            if (button != nil)
                [button sendActionsForControlEvents:UIControlEventTouchUpInside];
            break;
        }
        case UITouchPhaseCancelled:
            [self endTrackingTouch];
            break;
        default:
            break;
    }
}

- (void)scrollWhileSelecting
{
    if (_dismissing || _scrollStep == 0 || self.superview == nil)
        return;
    CGFloat limit = MAX(0, _rows.contentSize.height - _rows.bounds.size.height);
    CGFloat next = MAX(0, MIN(limit, _rows.contentOffset.y + _scrollStep));
    if (next == _rows.contentOffset.y)
        return;
    _rows.contentOffset = CGPointMake(0, next);
    [self setTrackedButton:[self trackableButtonAtPoint:_pressPoint]];
    [self performSelector:@selector(scrollWhileSelecting) withObject:nil afterDelay:1.0 / 30.0];
}

- (void)trackButtonPress:(UILongPressGestureRecognizer *)press
{
    if (_anchorButton == nil || _dismissing)
        return;
    _pressPoint = [press locationInView:self];
    if (press.state == UIGestureRecognizerStateChanged)
    {
        CGPoint p = [self convertPoint:_pressPoint toView:_card];
        CGFloat step = 0;
        if (_rows.scrollEnabled && CGRectContainsPoint(_card.bounds, p))
            step = p.y < 24 ? -6 : (p.y > _card.bounds.size.height - 24 ? 6 : 0);
        if (_scrollStep != step)
        {
            _scrollStep = step;
            [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(scrollWhileSelecting) object:nil];
            [self scrollWhileSelecting];
        }
        [self setTrackedButton:[self trackableButtonAtPoint:_pressPoint]];
    }
    else if (press.state == UIGestureRecognizerStateEnded)
    {
        _scrollStep = 0;
        UIButton *target = [self trackableButtonAtPoint:_pressPoint];
        [self setTrackedButton:nil];
        if (target != nil)
            [self rowPressed:target];
        else if (!CGRectContainsPoint(CGRectInset(_sourceRect, -8, -8), _pressPoint))
            [self outsidePressed];
    }
    else if (press.state == UIGestureRecognizerStateCancelled)
        [self outsidePressed];
}

- (void)dismissAnimated:(bool)animated completion:(void (^)(void))completion
{
    if (_dismissing)
        return;
    _dismissing = true;
    if (_anchorButton != nil)
    {
        _scrollStep = 0;
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(scrollWhileSelecting) object:nil];
        [self setTrackedButton:nil];
        if (animated)
        {
            CALayer *visible = _cardShadow.layer.presentationLayer;
            CABasicAnimation *close = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
            close.fromValue = [visible valueForKeyPath:@"transform.scale"] ?: @1;
            close.toValue = @0.72;
            close.duration = 0.15;
            close.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
            [_cardShadow.layer addAnimation:close forKey:@"appear"];
        }
    }
    else
        [self endTrackingTouch];
    void (^finish)(BOOL) = ^(__unused BOOL finished)
    {
        [self removeFromSuperview];
        void (^dismissed)(void) = self.dismissed;
        self.dismissed = nil;
        if (dismissed != nil)
            dismissed();
        if (completion != nil)
            completion();
    };
    if (animated && _presented && self.superview != nil)
    {
        _dismissCompletion = [^{ finish(true); } copy];
        [self animateDismissal];
        [self performSelector:@selector(completeDismissal) withObject:nil afterDelay:TGMessageMenuIOSDismissDuration];
        return;
    }
    if (animated)
        [UIView animateWithDuration:0.15 animations:^{ self.alpha = 0; } completion:finish];
    else
        finish(true);
}

- (void)openReactionPicker
{
    [self performAction:@{@"action": @"reaction"}];
}

- (void)outsidePressed
{
    [self dismissAnimated:true completion:nil];
}

- (void)performAction:(NSDictionary *)action
{
    void (^selected)(NSDictionary *) = self.actionSelected;
    if ([action[@"keepsOpen"] boolValue] && selected)
        selected(action);
    else
        [self dismissAnimated:true completion:^{ if (selected != nil) selected(action); }];
}

- (void)rowPressed:(UIButton *)button
{
    NSDictionary *action = [self actionForButton:button];
    if ([action[@"action"] isEqualToString:TGMessageMenuMoreAction] || [action[@"action"] isEqualToString:TGMessageMenuBackAction])
    {
        [self setRowButton:button highlighted:false];
        [self setSubmenuVisible:[action[@"action"] isEqualToString:TGMessageMenuMoreAction]];
        return;
    }
    if (action != nil && ![action[@"disabled"] boolValue])
        [self performAction:action];
}

- (void)rowLongPressed:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateBegan)
        return;
    NSDictionary *action = [self actionForButton:(UIButton *)recognizer.view];
    if (action[@"longPressAction"] != nil && ![action[@"disabled"] boolValue])
        [self performAction:@{@"action": action[@"longPressAction"]}];
}

- (void)toolPressed:(UIButton *)button
{
    if (button.tag >= 0 && (NSUInteger)button.tag < _toolbarActions.count)
        [self performAction:_toolbarActions[(NSUInteger)button.tag]];
}

- (void)reactionPressed:(UIButton *)button
{
    if (button.tag < 0 || (NSUInteger)button.tag >= _reactions.count)
        return;
    NSString *reaction = _reactions[(NSUInteger)button.tag];
    void (^selected)(NSString *) = self.reactionSelected;
    [self dismissAnimated:true completion:^{ if (selected != nil) selected(reaction); }];
}

- (void)customReactionsPressed
{
    void (^requested)(void) = self.customReactionsRequested;
    [self dismissAnimated:true completion:^{ if (requested != nil) requested(); }];
}

- (void)expandPressed
{
    _expanded = !_expanded;
    [self rebuildReactions];
    [self setNeedsLayout];
}

@end

@interface TGMessageMenuPreviewCollectionItemView : TGCollectionItemView
- (void)refreshPreview;
@end

@implementation TGMessageMenuPreviewCollectionItemView
{
    TGMessageContextMenu *_menu;
    bool _menuTelegramDesign;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        [self rebuildMenu];
    }
    return self;
}

- (void)rebuildMenu
{
    [_menu removeFromSuperview];
    NSArray *actions = @[
        @{@"title": TGLocalized(@"Conversation.ContextMenuReply"), @"action": @"reply"},
        @{@"title": TGLocalized(@"Conversation.ContextMenuCopy"), @"action": @"copy"},
        @{@"title": TGLocalized(@"Conversation.Pin"), @"action": @"pin"},
        @{@"title": TGLocalized(@"Conversation.ContextMenuForward"), @"action": @"forward"},
        @{@"title": TGLocalized(@"Conversation.ContextMenuDelete"), @"action": @"delete", @"destructive": @true},
        @{@"title": TGLocalized(@"Common.Select"), @"action": @"select"}
    ];
    _menu = [[TGMessageContextMenu alloc] initWithActions:actions style:[TGMessageContextMenu currentStyle] sourceRect:CGRectMake(16, 0, 120, 1) previewImage:nil backgroundImage:nil];
    _menuTelegramDesign = TGMessageMenuTelegramDesignEnabled();
    _menu.previewMode = true;
    _menu.userInteractionEnabled = false;
    [_menu setReactions:@[@"❤️", @"🔥", @"👏", @"🙈", @"🐳", @"😈", @"🤡"] chosenReactions:nil customReactionsAvailable:false];
    [self addSubview:_menu];
    [self setNeedsLayout];
}

- (void)refreshPreview
{
    TGMessageMenuPreviewCollectionItem *item = (TGMessageMenuPreviewCollectionItem *)self.boundItem;
    if (_menu.style != [TGMessageContextMenu currentStyle] || _menuTelegramDesign != TGMessageMenuTelegramDesignEnabled())
        [self rebuildMenu];
    _menu.menuScale = item.menuScale;
    [self setNeedsLayout];
    [_menu layoutIfNeeded];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect frame = [self classicIOS6GroupedFrame];
    _menu.frame = CGRectMake(frame.origin.x, 0, frame.size.width, self.bounds.size.height);
}

@end

@implementation TGMessageMenuPreviewCollectionItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.selectable = false;
        self.highlightable = false;
        _menuScale = 1.0f;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGMessageMenuPreviewCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, 380);
}

- (void)bindView:(TGCollectionItemView *)view
{
    [super bindView:view];
    [(TGMessageMenuPreviewCollectionItemView *)view refreshPreview];
}

- (void)setMenuScale:(CGFloat)menuScale
{
    if (!isfinite(menuScale))
        return;
    _menuScale = MAX(0.7f, MIN(1.3f, menuScale));
    [(TGMessageMenuPreviewCollectionItemView *)self.boundView refreshPreview];
}

@end
