#import "TGMaterialNavigationBarDecorator.h"

#import "../OnegramUI/Material/OGMaterialGlyphs.h"
#import "../OnegramUI/Material/OGMaterialRipple.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "../OnegramPlatform/OGPlatformText.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"
#import "../OnegramPlatform/OGPlatformVersion.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"

static const NSInteger TGMaterialNavigationOwnTag = 0x4F474D4E;
static const NSInteger TGMaterialNavigationBackTag = 0x4F474D42;
static const CGFloat TGMaterialNavigationTitleFontSize = 20.0f;
static const CGFloat TGMaterialNavigationIconInset = 4.0f;
static const CGFloat TGMaterialNavigationTitleInset = 16.0f;
static const CGFloat TGMaterialNavigationTitleBackInset = 72.0f;
static const CGFloat TGMaterialNavigationItemSpacing = 8.0f;

static bool TGMaterialNavigationClassNameContains(UIView *view, NSString *fragment)
{
    return [NSStringFromClass([view class]) rangeOfString:fragment].location != NSNotFound;
}

static bool TGMaterialNavigationIsSystemContainer(UIView *view)
{
    NSString *name = NSStringFromClass([view class]);
    return [name hasPrefix:@"_UI"] || [name hasPrefix:@"UINavigation"];
}

static bool TGMaterialNavigationContainsClassFragment(UIView *view, NSString *fragment, NSUInteger depth)
{
    if (TGMaterialNavigationClassNameContains(view, fragment))
        return true;
    if (depth == 0)
        return false;
    for (UIView *child in view.subviews)
    {
        if (TGMaterialNavigationContainsClassFragment(child, fragment, depth - 1))
            return true;
    }
    return false;
}

static bool TGMaterialNavigationIsDrawnTitle(UIView *view)
{
    return iosMajorVersion() < 7 && TGMaterialNavigationClassNameContains(view, @"NavigationItemView");
}

static bool TGMaterialNavigationIsOwnView(UIView *view)
{
    return view.tag == TGMaterialNavigationOwnTag || view.tag == TGMaterialNavigationBackTag;
}

static bool TGMaterialNavigationViewVisible(UIView *view, UIView *root)
{
    for (UIView *current = view; current != nil && current != root; current = current.superview)
    {
        if (current.hidden || current.alpha < 0.01f)
            return false;
    }
    return true;
}

static bool TGMaterialNavigationColorIsDark(UIColor *color)
{
    if (color == nil)
        return false;
    CGColorRef cgColor = color.CGColor;
    size_t count = CGColorGetNumberOfComponents(cgColor);
    const CGFloat *components = CGColorGetComponents(cgColor);
    if (components == NULL || count == 0)
        return false;
    CGFloat luminance = count >= 3 ? components[0] * 0.299f + components[1] * 0.587f + components[2] * 0.114f : components[0];
    return luminance < 0.5f;
}

@interface TGMaterialNavigationBarDecorator ()
{
    UIView *_fillView;
    UIColor *_backgroundColor;
    UIColor *_titleColor;
    UIColor *_iconColor;
    UIImage *_backArrowImage;
    bool _dark;
    bool _titleStyleApplied;
    CGFloat _leadingLimit;
    CGFloat _trailingLimit;
}

@end

@implementation TGMaterialNavigationBarDecorator

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        [self updateColorsWithPallete:nil];
    return self;
}

- (void)updateColorsWithPallete:(TGNavigationBarPallete *)navigationPallete
{
    TGNavigationBarPallete *currentPallete = navigationPallete ?: [TGPresentation current].navigationBarPallete;
    _backgroundColor = currentPallete.backgroundColor;
    _titleColor = currentPallete.titleColor;
    _dark = TGMaterialNavigationColorIsDark(_backgroundColor);
    _titleStyleApplied = false;
    UIColor *iconColor = _titleColor != nil ? _titleColor : (_dark ? [UIColor whiteColor] : [UIColor blackColor]);
    if (_backArrowImage == nil || ![iconColor isEqual:_iconColor])
        _backArrowImage = OGMaterialBackArrowImage(iconColor);
    _iconColor = iconColor;
    _fillView.backgroundColor = _backgroundColor;
}

- (void)navigationBar:(TGNavigationBar *)__unused navigationBar attachToBackgroundContainer:(UIView *)backgroundContainer
{
    if (_fillView == nil)
    {
        _fillView = [[UIView alloc] initWithFrame:backgroundContainer.bounds];
        _fillView.tag = TGMaterialNavigationOwnTag;
        _fillView.userInteractionEnabled = false;
        [self updateColorsWithPallete:nil];
    }
    [backgroundContainer insertSubview:_fillView atIndex:0];
}

- (void)navigationBar:(TGNavigationBar *)navigationBar applyPallete:(TGNavigationBarPallete *)pallete
{
    [self updateColorsWithPallete:pallete];
    [self applyTitleStyleToNavigationBar:navigationBar];
    [navigationBar setNeedsLayout];
}

- (void)applyTitleStyleToNavigationBar:(TGNavigationBar *)navigationBar
{
    if (_titleStyleApplied && iosMajorVersion() >= 5)
        return;
    _titleStyleApplied = true;
    OGPlatformApplyNavigationBarTitleStyle(navigationBar, _titleColor, [UIColor clearColor], CGSizeZero, TGMediumSystemFontOfSize(TGMaterialNavigationTitleFontSize));
}

- (void)navigationBarWillLayout:(TGNavigationBar *)navigationBar
{
    [self resetTransformsInView:navigationBar navigationBar:navigationBar];
}

- (void)resetTransformsInView:(UIView *)view navigationBar:(TGNavigationBar *)navigationBar
{
    for (UIView *child in view.subviews)
    {
        if (child == _fillView.superview || TGMaterialNavigationIsOwnView(child))
            continue;
        if (([child isKindOfClass:[UILabel class]] || TGMaterialNavigationIsDrawnTitle(child)) && !CGAffineTransformIsIdentity(child.transform))
            child.transform = CGAffineTransformIdentity;
        if (view == navigationBar || TGMaterialNavigationIsSystemContainer(child) || [child isKindOfClass:[UIControl class]])
            [self resetTransformsInView:child navigationBar:navigationBar];
    }
}

- (void)navigationBarDidLayout:(TGNavigationBar *)navigationBar
{
    UIView *container = _fillView.superview;
    if (container != nil)
    {
        _fillView.frame = container.bounds;
    }
    [self applyTitleStyleToNavigationBar:navigationBar];

    UIEdgeInsets sideInsets = [self sideInsetsForNavigationBar:navigationBar];
    CGFloat width = navigationBar.bounds.size.width;
    _leadingLimit = sideInsets.left + TGMaterialNavigationTitleInset;
    _trailingLimit = width - sideInsets.right - TGMaterialNavigationTitleInset;
    [self decorateSubviewsOfView:navigationBar navigationBar:navigationBar];
    [self alignTitleInNavigationBar:navigationBar];
}

- (UIEdgeInsets)sideInsetsForNavigationBar:(TGNavigationBar *)navigationBar
{
    UIEdgeInsets safeArea = OGPlatformSafeAreaInsets(navigationBar);
    return UIEdgeInsetsMake(0.0f, safeArea.left, 0.0f, safeArea.right);
}

- (void)decorateSubviewsOfView:(UIView *)view navigationBar:(TGNavigationBar *)navigationBar
{
    CGFloat width = navigationBar.bounds.size.width;
    for (UIView *child in [view.subviews copy])
    {
        if (child == _fillView.superview || TGMaterialNavigationIsOwnView(child))
            continue;
        if (TGMaterialNavigationClassNameContains(child, @"BackIndicator"))
        {
            child.hidden = true;
            continue;
        }
        bool controlOrItemView = [child isKindOfClass:[UIControl class]] || TGMaterialNavigationClassNameContains(child, @"NavigationItemButtonView");
        if (controlOrItemView && (TGMaterialNavigationClassNameContains(child, @"NavigationItemButtonView") || TGMaterialNavigationContainsClassFragment(child, @"BackButton", 3)))
        {
            [self decorateBackButton:child navigationBar:navigationBar];
            if (TGMaterialNavigationViewVisible(child, navigationBar))
                _leadingLimit = MAX(_leadingLimit, [self sideInsetsForNavigationBar:navigationBar].left + TGMaterialNavigationTitleBackInset);
            continue;
        }
        if ([child isKindOfClass:[UIControl class]] && TGMaterialNavigationViewVisible(child, navigationBar) && width > 1.0f)
        {
            CGRect frame = [child convertRect:child.bounds toView:navigationBar];
            if (frame.size.width < width * 0.48f)
            {
                if (CGRectGetMidX(frame) < width * 0.36f)
                    _leadingLimit = MAX(_leadingLimit, CGRectGetMaxX(frame) + TGMaterialNavigationItemSpacing);
                else if (CGRectGetMidX(frame) > width * 0.64f)
                    _trailingLimit = MIN(_trailingLimit, CGRectGetMinX(frame) - TGMaterialNavigationItemSpacing);
            }
            continue;
        }
        if (view == navigationBar || TGMaterialNavigationIsSystemContainer(child))
            [self decorateSubviewsOfView:child navigationBar:navigationBar];
    }
}

- (UILabel *)titleLabelInView:(UIView *)view title:(NSString *)title navigationBar:(TGNavigationBar *)navigationBar
{
    for (UIView *child in view.subviews)
    {
        if (child == _fillView.superview || TGMaterialNavigationIsOwnView(child) || !TGMaterialNavigationViewVisible(child, navigationBar))
            continue;
        if ([child isKindOfClass:[UILabel class]] && [((UILabel *)child).text isEqualToString:title])
        {
            CGRect frame = [child convertRect:child.bounds toView:navigationBar];
            if (fabs(CGRectGetMidX(frame) - CGRectGetMidX(navigationBar.bounds)) <= navigationBar.bounds.size.width * 0.3f)
                return (UILabel *)child;
        }
        if (TGMaterialNavigationIsSystemContainer(child) || view == navigationBar)
        {
            UILabel *nested = [self titleLabelInView:child title:title navigationBar:navigationBar];
            if (nested != nil)
                return nested;
        }
    }
    return nil;
}

- (void)alignTitleInNavigationBar:(TGNavigationBar *)navigationBar
{
    UINavigationItem *item = navigationBar.topItem;
    NSString *title = item.title;
    if (item == nil || item.titleView != nil || title.length == 0)
        return;
    UILabel *label = [self titleLabelInView:navigationBar title:title navigationBar:navigationBar];
    if (label == nil)
    {
        [self alignDrawnTitleForItem:item navigationBar:navigationBar];
        return;
    }
    CGRect frame = [label convertRect:label.bounds toView:navigationBar];
    CGFloat textWidth = MIN(frame.size.width, [label sizeThatFits:CGSizeMake(CGFLOAT_MAX, frame.size.height)].width);
    CGFloat available = _trailingLimit - _leadingLimit;
    if (textWidth < 1.0f || textWidth > available)
        return;
    CGFloat textMinX = CGRectGetMidX(frame) - textWidth * 0.5f;
    if (label.textAlignment == NSTextAlignmentLeft)
        textMinX = frame.origin.x;
    else if (label.textAlignment == NSTextAlignmentRight)
        textMinX = CGRectGetMaxX(frame) - textWidth;
    CGFloat offset = OGPlatformPixelRound(_leadingLimit - textMinX);
    if (fabs(offset) < 0.5f)
        return;
    CGPoint origin = [navigationBar convertPoint:CGPointZero toView:label.superview];
    CGPoint shifted = [navigationBar convertPoint:CGPointMake(offset, 0.0f) toView:label.superview];
    label.transform = CGAffineTransformMakeTranslation(shifted.x - origin.x, 0.0f);
}

- (void)alignDrawnTitleForItem:(UINavigationItem *)item navigationBar:(TGNavigationBar *)navigationBar
{
    SEL itemSelector = NSSelectorFromString(@"navigationItem");
    UIView *titleView = nil;
    for (UIView *child in navigationBar.subviews)
    {
        if (!TGMaterialNavigationIsDrawnTitle(child) || !TGMaterialNavigationViewVisible(child, navigationBar))
            continue;
        if ([child respondsToSelector:itemSelector])
        {
            id (*readItem)(id, SEL) = (id (*)(id, SEL))[child methodForSelector:itemSelector];
            if (readItem(child, itemSelector) != item)
                continue;
        }
        else if (titleView != nil)
            return;
        titleView = child;
    }
    if (titleView == nil)
        return;
    CGSize textSize = OGPlatformTextSize(item.title, TGMediumSystemFontOfSize(TGMaterialNavigationTitleFontSize), CGSizeMake(CGFLOAT_MAX, navigationBar.bounds.size.height), UILineBreakModeTailTruncation);
    CGRect frame = titleView.frame;
    CGFloat textWidth = MIN(frame.size.width, textSize.width);
    if (textWidth < 1.0f || textWidth > _trailingLimit - _leadingLimit)
        return;
    CGFloat offset = OGPlatformPixelRound(_leadingLimit - (CGRectGetMidX(frame) - textWidth * 0.5f));
    if (fabs(offset) >= 0.5f)
        titleView.transform = CGAffineTransformMakeTranslation(offset, 0.0f);
}

- (void)decorateBackButton:(UIView *)backButton navigationBar:(TGNavigationBar *)navigationBar
{
    UIView *backContainer = nil;
    for (UIView *child in backButton.subviews)
    {
        if (child.tag == TGMaterialNavigationBackTag)
            backContainer = child;
        else
            child.hidden = true;
    }

    UIImageView *arrowView = nil;
    OGMaterialRippleView *rippleView = nil;
    if (backContainer == nil)
    {
        backContainer = [[UIView alloc] init];
        backContainer.tag = TGMaterialNavigationBackTag;
        backContainer.userInteractionEnabled = false;
        backContainer.backgroundColor = [UIColor clearColor];
        rippleView = [[OGMaterialRippleView alloc] init];
        rippleView.unbounded = true;
        rippleView.layer.cornerRadius = OGMaterialIconButtonSide * 0.5f;
        [backContainer addSubview:rippleView];
        if ([backButton isKindOfClass:[UIControl class]])
            [rippleView trackControl:(UIControl *)backButton];
        arrowView = [[UIImageView alloc] init];
        [backContainer addSubview:arrowView];
        [backButton addSubview:backContainer];
    }
    else
    {
        for (UIView *child in backContainer.subviews)
        {
            if ([child isKindOfClass:[OGMaterialRippleView class]])
                rippleView = (OGMaterialRippleView *)child;
            else if ([child isKindOfClass:[UIImageView class]])
                arrowView = (UIImageView *)child;
        }
    }

    rippleView.rippleColor = OGMaterialRippleColor(_dark);
    arrowView.image = _backArrowImage;

    CGFloat side = OGMaterialIconButtonSide;
    CGRect barFrame = CGRectMake([self sideInsetsForNavigationBar:navigationBar].left + TGMaterialNavigationIconInset, CGFloor((navigationBar.bounds.size.height - side) * 0.5f), side, side);
    backContainer.frame = [navigationBar convertRect:barFrame toView:backButton];
    rippleView.frame = backContainer.bounds;
    arrowView.frame = backContainer.bounds;
    [backButton bringSubviewToFront:backContainer];
    backButton.accessibilityLabel = TGLocalized(@"Common.Back");
}

@end
