#import "TGOnegramChatThemes.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "TGPresentationPallete.h"
#import "TGOnegramSettings.h"
#import "TGTelegraph.h"
#import "TGCustomActionSheet.h"

NSString *const TGOnegramChatThemeDidChangeNotification = @"TGOnegramChatThemeDidChangeNotification";

static bool TGOnegramChatThemeComponents(UIColor *color, CGFloat *red, CGFloat *green, CGFloat *blue)
{
    if (color == nil)
        return false;
    CGColorRef cgColor = color.CGColor;
    size_t count = CGColorGetNumberOfComponents(cgColor);
    const CGFloat *components = CGColorGetComponents(cgColor);
    if (components == NULL)
        return false;
    if (count >= 3)
    {
        *red = components[0];
        *green = components[1];
        *blue = components[2];
        return true;
    }
    if (count >= 1)
    {
        *red = *green = *blue = components[0];
        return true;
    }
    return false;
}

static UIColor *TGOnegramChatThemeBlend(UIColor *from, UIColor *to, CGFloat amount)
{
    CGFloat r1 = 0.0f, g1 = 0.0f, b1 = 0.0f, r2 = 0.0f, g2 = 0.0f, b2 = 0.0f;
    if (!TGOnegramChatThemeComponents(from, &r1, &g1, &b1) || !TGOnegramChatThemeComponents(to, &r2, &g2, &b2))
        return to;
    return [UIColor colorWithRed:r1 + (r2 - r1) * amount green:g1 + (g2 - g1) * amount blue:b1 + (b2 - b1) * amount alpha:1.0f];
}

static CGFloat TGOnegramChatThemeLuminance(UIColor *color)
{
    CGFloat r = 0.0f, g = 0.0f, b = 0.0f;
    if (!TGOnegramChatThemeComponents(color, &r, &g, &b))
        return 0.5f;
    return 0.299f * r + 0.587f * g + 0.114f * b;
}

static bool TGOnegramChatThemeColorsMatch(UIColor *lhs, UIColor *rhs)
{
    CGFloat r1 = 0.0f, g1 = 0.0f, b1 = 0.0f, r2 = 0.0f, g2 = 0.0f, b2 = 0.0f;
    if (!TGOnegramChatThemeComponents(lhs, &r1, &g1, &b1) || !TGOnegramChatThemeComponents(rhs, &r2, &g2, &b2))
        return false;
    if (CGColorGetAlpha(lhs.CGColor) < 0.99f || CGColorGetAlpha(rhs.CGColor) < 0.99f)
        return false;
    return ABS(r1 - r2) < 0.004f && ABS(g1 - g2) < 0.004f && ABS(b1 - b2) < 0.004f;
}

@interface TGOnegramChatThemePallete : NSProxy
{
    TGPresentationPallete *_base;
    UIColor *_accentColor;
    UIColor *_baseAccentColor;
    UIColor *_baseBubbleColor;
    UIColor *_bubbleColor;
    NSMutableDictionary *_colors;
}

- (instancetype)initWithBase:(TGPresentationPallete *)base accentColor:(UIColor *)accentColor;
- (TGPresentationPallete *)og_basePallete;

@end

@implementation TGOnegramChatThemePallete

- (instancetype)initWithBase:(TGPresentationPallete *)base accentColor:(UIColor *)accentColor
{
    _base = base;
    _accentColor = accentColor;
    _baseAccentColor = base.accentColor;
    _baseBubbleColor = base.chatOutgoingBubbleColor;
    if (TGOnegramChatThemeColorsMatch(_baseBubbleColor, _baseAccentColor))
        _bubbleColor = accentColor;
    else if (TGOnegramChatThemeLuminance(_baseBubbleColor) > 0.6f)
        _bubbleColor = TGOnegramChatThemeBlend([UIColor whiteColor], accentColor, 0.22f);
    else
        _bubbleColor = TGOnegramChatThemeBlend(_baseBubbleColor, accentColor, 0.45f);
    _colors = [[NSMutableDictionary alloc] init];
    return self;
}

- (TGPresentationPallete *)og_basePallete
{
    return _base;
}

- (BOOL)isKindOfClass:(Class)aClass
{
    return [_base isKindOfClass:aClass];
}

- (BOOL)isMemberOfClass:(Class)aClass
{
    return [_base isMemberOfClass:aClass];
}

- (BOOL)respondsToSelector:(SEL)selector
{
    return selector == @selector(og_basePallete) || [_base respondsToSelector:selector];
}

- (BOOL)conformsToProtocol:(Protocol *)protocol
{
    return [_base conformsToProtocol:protocol];
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)selector
{
    return [_base methodSignatureForSelector:selector];
}

- (UIColor *)mappedColorForSelector:(SEL)selector original:(UIColor *)original
{
    NSString *name = NSStringFromSelector(selector);
    if ([name isEqualToString:@"chatOutgoingBubbleColor"])
        return _bubbleColor;
    if ([name isEqualToString:@"chatOutgoingBubbleBorderColor"])
        return CGColorGetAlpha(original.CGColor) < 0.01f ? original : TGOnegramChatThemeBlend(_bubbleColor, [UIColor blackColor], 0.12f);
    if (TGOnegramChatThemeColorsMatch(original, _baseAccentColor))
        return _accentColor;
    if (TGOnegramChatThemeColorsMatch(original, _baseBubbleColor))
        return _bubbleColor;
    return original;
}

- (void)forwardInvocation:(NSInvocation *)invocation
{
    [invocation invokeWithTarget:_base];
    NSMethodSignature *signature = invocation.methodSignature;
    if (signature.methodReturnLength != sizeof(id) || strcmp(signature.methodReturnType, @encode(id)) != 0 || invocation.selector == @selector(og_basePallete))
        return;
    __unsafe_unretained id original = nil;
    [invocation getReturnValue:&original];
    if (![original isKindOfClass:[UIColor class]])
        return;
    NSString *name = NSStringFromSelector(invocation.selector);
    UIColor *mapped = nil;
    @synchronized (_colors)
    {
        mapped = _colors[name];
        if (mapped == nil)
        {
            mapped = [self mappedColorForSelector:invocation.selector original:original];
            _colors[name] = mapped;
        }
    }
    __unsafe_unretained UIColor *result = mapped;
    [invocation setReturnValue:&result];
}

@end

@implementation TGOnegramChatThemes

+ (NSString *)storageKey
{
    return [[NSString alloc] initWithFormat:@"Onegram.ChatThemes@%lld", (long long)TGTelegraphInstance.clientUserId];
}

+ (UIColor *)accentColorForPeerId:(int64_t)peerId
{
    if (peerId == 0)
        return nil;
    NSDictionary *themes = [[NSUserDefaults standardUserDefaults] dictionaryForKey:[self storageKey]];
    NSNumber *value = themes[[[NSString alloc] initWithFormat:@"%lld", (long long)peerId]];
    if (![value isKindOfClass:[NSNumber class]])
        return nil;
    return UIColorRGB((uint32_t)[value unsignedIntValue]);
}

+ (void)setAccentColor:(UIColor *)color forPeerId:(int64_t)peerId
{
    if (peerId == 0)
        return;
    NSMutableDictionary *themes = [[NSMutableDictionary alloc] initWithDictionary:[[NSUserDefaults standardUserDefaults] dictionaryForKey:[self storageKey]] ?: @{}];
    NSString *key = [[NSString alloc] initWithFormat:@"%lld", (long long)peerId];
    CGFloat r = 0.0f, g = 0.0f, b = 0.0f;
    if (color != nil && TGOnegramChatThemeComponents(color, &r, &g, &b))
        themes[key] = @(((uint32_t)lround(r * 255.0) << 16) | ((uint32_t)lround(g * 255.0) << 8) | (uint32_t)lround(b * 255.0));
    else
        [themes removeObjectForKey:key];
    [[NSUserDefaults standardUserDefaults] setObject:themes forKey:[self storageKey]];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramChatThemeDidChangeNotification object:nil userInfo:@{@"peerId": @(peerId)}];
}

+ (TGPresentation *)presentationForPeerId:(int64_t)peerId basePresentation:(TGPresentation *)basePresentation
{
    UIColor *accentColor = [self accentColorForPeerId:peerId];
    if (basePresentation == nil || accentColor == nil || ![TGOnegramSettings boolForKey:TGOnegramSettingMessagesChatThemes] || [TGPresentation brandedIOS6Style] || [TGPresentation messagesStyle])
        return basePresentation;
    TGPresentationPallete *basePallete = basePresentation.pallete;
    if ([(id)basePallete respondsToSelector:@selector(og_basePallete)])
        basePallete = [(TGOnegramChatThemePallete *)basePallete og_basePallete];
    TGPresentationPallete *pallete = (TGPresentationPallete *)[[TGOnegramChatThemePallete alloc] initWithBase:basePallete accentColor:accentColor];
    return [TGPresentation presentationWithPallete:pallete bubbleRadius:[TGOnegramSettings integerForKey:TGOnegramSettingMessagesBubbleRadius]];
}

+ (void)presentPickerForPeerId:(int64_t)peerId fromController:(UIViewController *)controller
{
    if (peerId == 0 || controller == nil)
        return;
    NSArray *colors = @[@0x3d8ae5, @0x2fb16d, @0xf2552c, @0xe5427c, @0x8a5ce6, @0xf5a623, @0x1fb5b5, @0x6d7b8c];
    NSArray *titles = @[TGLocalized(@"OnegramChatTheme.Blue"), TGLocalized(@"OnegramChatTheme.Green"), TGLocalized(@"OnegramChatTheme.Red"), TGLocalized(@"OnegramChatTheme.Pink"), TGLocalized(@"OnegramChatTheme.Violet"), TGLocalized(@"OnegramChatTheme.Orange"), TGLocalized(@"OnegramChatTheme.Teal"), TGLocalized(@"OnegramChatTheme.Gray")];
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < colors.count; index++)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:titles[index] action:[colors[index] stringValue]]];
    if ([self accentColorForPeerId:peerId] != nil)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramChatTheme.Default") action:@"default" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    [[[TGCustomActionSheet alloc] initWithTitle:TGLocalized(@"OnegramChatTheme.Title") actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"cancel"])
            return;
        if ([action isEqualToString:@"default"])
            [TGOnegramChatThemes setAccentColor:nil forPeerId:peerId];
        else
            [TGOnegramChatThemes setAccentColor:UIColorRGB((uint32_t)[action longLongValue]) forPeerId:peerId];
    } target:controller] showInView:controller.view];
}

@end
