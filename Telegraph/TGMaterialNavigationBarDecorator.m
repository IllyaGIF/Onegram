#import "TGMaterialNavigationBarDecorator.h"

#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "../OnegramPlatform/OGPlatformText.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"
#import "../OnegramUI/Current/OGCurrentGlassView.h"
#import "../OnegramUI/Material/OGMaterialGlyphs.h"
#import "../OnegramUI/Material/OGMaterialNavigationButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMaterialDesign.h"
#import "TGPresentation.h"
#import "TGPresentationPallete.h"

static const CGFloat TGMaterialNavigationTitleFontSize = 20.0f;
static const CGFloat TGMaterialNavigationSideInset = 12.0f;
static const CGFloat TGMaterialNavigationTitleSpacing = 4.0f;
static const CGFloat TGMaterialNavigationEdgeFadeLength = 8.0f;

static bool TGMaterialNavigationClassNameContains(UIView *view, NSString *fragment)
{
    return [NSStringFromClass([view class]) rangeOfString:fragment].location != NSNotFound;
}

static bool TGMaterialNavigationIsSystemContainer(UIView *view)
{
    NSString *name = NSStringFromClass([view class]);
    return [name hasPrefix:@"_UI"] || [name hasPrefix:@"UINavigation"];
}

static bool TGMaterialNavigationIsDrawnTitle(UIView *view)
{
    return iosMajorVersion() < 7 && TGMaterialNavigationClassNameContains(view, @"NavigationItemView");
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

@interface TGMaterialNavigationBarDecorator ()
{
    UIColor *_appliedTitleColor;
    UIColor *_pageEdgeColor;
}

@end

@implementation TGMaterialNavigationBarDecorator

- (CGFloat)sideInset
{
    return TGMaterialNavigationSideInset;
}

- (UIFont *)titleFont
{
    return TGMediumSystemFontOfSize(TGMaterialNavigationTitleFontSize);
}

- (bool)displaysChatInNavigationBar:(TGNavigationBar *)navigationBar
{
    return [navigationBar.topItem.titleView conformsToProtocol:@protocol(TGMaterialNavigationPalleteSource)];
}

- (CGFloat)edgeOpacityForNavigationBar:(TGNavigationBar *)navigationBar
{
    return [self displaysChatInNavigationBar:navigationBar] ? [super edgeOpacityForNavigationBar:navigationBar] : 1.0f;
}

- (CGFloat)edgeExtensionForNavigationBar:(TGNavigationBar *)navigationBar
{
    return [self displaysChatInNavigationBar:navigationBar] ? [super edgeExtensionForNavigationBar:navigationBar] : navigationBar.visibleMusicPlayerHeight + TGMaterialNavigationEdgeFadeLength;
}

- (CGFloat)edgeFadeLengthForNavigationBar:(TGNavigationBar *)navigationBar
{
    return [self displaysChatInNavigationBar:navigationBar] ? [super edgeFadeLengthForNavigationBar:navigationBar] : TGMaterialNavigationEdgeFadeLength;
}

- (TGPresentationPallete *)palleteForNavigationBar:(TGNavigationBar *)navigationBar
{
    UIView *titleView = navigationBar.topItem.titleView;
    if ([titleView conformsToProtocol:@protocol(TGMaterialNavigationPalleteSource)])
    {
        TGPresentationPallete *pallete = [(id<TGMaterialNavigationPalleteSource>)titleView materialNavigationPallete];
        if (pallete != nil)
            return pallete;
    }
    id<TGMaterialNavigationPage> page = [self pageForNavigationBar:navigationBar];
    _pageEdgeColor = [page materialNavigationEdgeColor];
    TGPresentationPallete *pagePallete = [page materialNavigationPagePallete];
    return pagePallete != nil ? pagePallete : [super palleteForNavigationBar:navigationBar];
}

- (id<TGMaterialNavigationPage>)pageForNavigationBar:(TGNavigationBar *)navigationBar
{
    if (![(id)navigationBar.delegate isKindOfClass:[UINavigationController class]])
        return nil;
    UIViewController *controller = ((UINavigationController *)navigationBar.delegate).topViewController;
    if ([controller isKindOfClass:[UITabBarController class]])
        controller = ((UITabBarController *)controller).selectedViewController;
    return [controller conformsToProtocol:@protocol(TGMaterialNavigationPage)] ? (id<TGMaterialNavigationPage>)controller : nil;
}

- (UIColor *)edgeColorForPallete:(TGPresentationPallete *)pallete
{
    return [TGMaterialDesign pageColorForPallete:pallete];
}

- (UIColor *)buttonColorForPallete:(TGPresentationPallete *)pallete
{
    return [TGMaterialDesign controlColorForPallete:pallete];
}

- (UIColor *)titleColorForPallete:(TGPresentationPallete *)pallete navigationPallete:(TGNavigationBarPallete *)__unused navigationPallete
{
    return [TGMaterialDesign controlColorForPallete:pallete];
}

- (UIImage *)backArrowImageWithColor:(UIColor *)color
{
    return OGMaterialBackArrowImage(color);
}

- (void)adjustGlassView:(OGCurrentGlassView *)glassView forControl:(UIControl *)control
{
    if (![control isKindOfClass:[OGMaterialNavigationButton class]])
        return;
    OGMaterialNavigationButton *button = (OGMaterialNavigationButton *)control;
    glassView.cornerRadius = button.containerRadius;
    if (button.containerColor != nil)
        glassView.solidColor = button.containerColor;
}

- (void)applyTitleStyleToNavigationBar:(TGNavigationBar *)navigationBar
{
    if (iosMajorVersion() >= 5 && [_appliedTitleColor isEqual:self.titleColor])
        return;
    _appliedTitleColor = self.titleColor;
    [super applyTitleStyleToNavigationBar:navigationBar];
}

- (void)navigationBarWillLayout:(TGNavigationBar *)navigationBar
{
    [super navigationBarWillLayout:navigationBar];
    [self resetTitleTransformsInView:navigationBar navigationBar:navigationBar];
}

- (void)navigationBarDidLayout:(TGNavigationBar *)navigationBar
{
    [super navigationBarDidLayout:navigationBar];
    [self updateEdgeColor:_pageEdgeColor];
    UIView *titleView = navigationBar.topItem.titleView;
    if ([titleView conformsToProtocol:@protocol(TGMaterialNavigationTitleLayout)] && [titleView isDescendantOfView:navigationBar])
    {
        CGFloat leading = [navigationBar convertPoint:CGPointMake([self titleLeadingLimit], 0.0f) toView:titleView].x;
        CGFloat trailing = [navigationBar convertPoint:CGPointMake(self.trailingLimit, 0.0f) toView:titleView].x;
        [(id<TGMaterialNavigationTitleLayout>)titleView layoutMaterialTitleWithLeading:leading trailing:trailing];
        return;
    }
    [self alignTitleInNavigationBar:navigationBar];
}

- (CGFloat)titleLeadingLimit
{
    return self.leadingLimit + TGMaterialNavigationTitleSpacing;
}

- (void)resetTitleTransformsInView:(UIView *)view navigationBar:(TGNavigationBar *)navigationBar
{
    for (UIView *child in view.subviews)
    {
        if (child == [self backgroundContainer] || [self isOwnView:child])
            continue;
        if (([child isKindOfClass:[UILabel class]] || TGMaterialNavigationIsDrawnTitle(child)) && !CGAffineTransformIsIdentity(child.transform))
            child.transform = CGAffineTransformIdentity;
        if (view == navigationBar || TGMaterialNavigationIsSystemContainer(child))
            [self resetTitleTransformsInView:child navigationBar:navigationBar];
    }
}

- (UILabel *)titleLabelInView:(UIView *)view title:(NSString *)title navigationBar:(TGNavigationBar *)navigationBar
{
    for (UIView *child in view.subviews)
    {
        if (child == [self backgroundContainer] || [self isOwnView:child] || !TGMaterialNavigationViewVisible(child, navigationBar))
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
    CGFloat leadingLimit = [self titleLeadingLimit];
    CGFloat trailingLimit = self.trailingLimit;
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
    CGFloat available = trailingLimit - leadingLimit;
    if (textWidth < 1.0f || textWidth > available)
        return;
    CGFloat textMinX = CGRectGetMidX(frame) - textWidth * 0.5f;
    if (label.textAlignment == NSTextAlignmentLeft)
        textMinX = frame.origin.x;
    else if (label.textAlignment == NSTextAlignmentRight)
        textMinX = CGRectGetMaxX(frame) - textWidth;
    CGFloat offset = OGPlatformPixelRound(leadingLimit - textMinX);
    if (fabs(offset) < 0.5f)
        return;
    CGPoint origin = [navigationBar convertPoint:CGPointZero toView:label.superview];
    CGPoint shifted = [navigationBar convertPoint:CGPointMake(offset, 0.0f) toView:label.superview];
    label.transform = CGAffineTransformMakeTranslation(shifted.x - origin.x, 0.0f);
}

- (void)alignDrawnTitleForItem:(UINavigationItem *)item navigationBar:(TGNavigationBar *)navigationBar
{
    CGFloat leadingLimit = [self titleLeadingLimit];
    CGFloat trailingLimit = self.trailingLimit;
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
    CGSize textSize = OGPlatformTextSize(item.title, [self titleFont], CGSizeMake(CGFLOAT_MAX, navigationBar.bounds.size.height), UILineBreakModeTailTruncation);
    CGRect frame = titleView.frame;
    CGFloat textWidth = MIN(frame.size.width, textSize.width);
    if (textWidth < 1.0f || textWidth > trailingLimit - leadingLimit)
        return;
    CGFloat offset = OGPlatformPixelRound(leadingLimit - (CGRectGetMidX(frame) - textWidth * 0.5f));
    if (fabs(offset) >= 0.5f)
        titleView.transform = CGAffineTransformMakeTranslation(offset, 0.0f);
}

@end
