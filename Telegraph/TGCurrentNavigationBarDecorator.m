#import "TGCurrentNavigationBarDecorator.h"

#import "../OnegramUI/Current/OGCurrentEdgeEffectView.h"
#import "../OnegramUI/Current/OGCurrentGlassView.h"
#import "../OnegramUI/Current/OGCurrentNavigationGlyphs.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "../OnegramPlatform/OGPlatformText.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"
#import "../OnegramPlatform/OGPlatformVersion.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCurrentStyle.h"
#import "TGPresentation.h"
#import "TGPresentationPallete.h"

static const NSInteger TGCurrentNavigationGlassTag = 0x4F474E47;
static const NSInteger TGCurrentNavigationBackTag = 0x4F474E42;
static const CGFloat TGCurrentNavigationSideInset = 16.0f;
static const CGFloat TGCurrentNavigationTextInset = 12.0f;
static const CGFloat TGCurrentNavigationEdgeExtension = 24.0f;
static const CGFloat TGCurrentNavigationEdgeSize = 64.0f;
static const CGFloat TGCurrentNavigationButtonSpacing = 8.0f;
static const CGFloat TGCurrentNavigationEdgeOpacity = 0.75f;

@interface TGCurrentNavigationEdgeItem : NSObject
{
@public
    UIControl *_control;
    CGFloat _pillCenterX;
    CGFloat _pillWidth;
    CGFloat _layoutCenterX;
    CGFloat _layoutPillCenterX;
}
@end

@implementation TGCurrentNavigationEdgeItem
@end

static bool TGCurrentNavigationClassNameContains(UIView *view, NSString *fragment)
{
    return [NSStringFromClass([view class]) rangeOfString:fragment].location != NSNotFound;
}

static bool TGCurrentNavigationIsSystemContainer(UIView *view)
{
    NSString *name = NSStringFromClass([view class]);
    return [name hasPrefix:@"_UI"] || [name hasPrefix:@"UINavigation"];
}

static bool TGCurrentNavigationContainsClassFragment(UIView *view, NSString *fragment, NSUInteger depth)
{
    if (TGCurrentNavigationClassNameContains(view, fragment))
        return true;
    if (depth == 0)
        return false;
    for (UIView *child in view.subviews)
    {
        if (TGCurrentNavigationContainsClassFragment(child, fragment, depth - 1))
            return true;
    }
    return false;
}

static bool TGCurrentNavigationIsTitleControl(UIView *view)
{
    return TGCurrentNavigationClassNameContains(view, @"TitleControl");
}

static bool TGCurrentNavigationIsOwnView(UIView *view)
{
    return view.tag == TGCurrentNavigationGlassTag || view.tag == TGCurrentNavigationBackTag;
}

static UILabel *TGCurrentNavigationFirstLabel(UIView *view)
{
    for (UIView *child in view.subviews)
    {
        if (TGCurrentNavigationIsOwnView(child))
            continue;
        if ([child isKindOfClass:[UILabel class]] && !child.hidden && ((UILabel *)child).text.length != 0)
            return (UILabel *)child;
        UILabel *nested = TGCurrentNavigationFirstLabel(child);
        if (nested != nil)
            return nested;
    }
    return nil;
}

static UIImageView *TGCurrentNavigationFirstImageView(UIView *view)
{
    for (UIView *child in view.subviews)
    {
        if (TGCurrentNavigationIsOwnView(child))
            continue;
        if ([child isKindOfClass:[UIImageView class]] && !child.hidden && ((UIImageView *)child).image != nil)
            return (UIImageView *)child;
        UIImageView *nested = TGCurrentNavigationFirstImageView(child);
        if (nested != nil)
            return nested;
    }
    return nil;
}

@interface TGCurrentNavigationBarDecorator ()
{
    OGCurrentEdgeEffectView *_edgeView;
    TGPresentationPallete *_pallete;
    TGNavigationBarPallete *_navigationPallete;
    UIColor *_buttonColor;
    UIImage *_backArrowImage;
}

@end

@implementation TGCurrentNavigationBarDecorator

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        [self applyPallete:[TGPresentation current].pallete];
    return self;
}

- (CGFloat)sideInset
{
    return TGCurrentNavigationSideInset;
}

- (UIFont *)titleFont
{
    return TGSemiboldSystemFontOfSize(17.0f);
}

- (CGFloat)edgeOpacityForNavigationBar:(TGNavigationBar *)__unused navigationBar
{
    return TGCurrentNavigationEdgeOpacity;
}

- (CGFloat)edgeExtensionForNavigationBar:(TGNavigationBar *)__unused navigationBar
{
    return TGCurrentNavigationEdgeExtension;
}

- (CGFloat)edgeFadeLengthForNavigationBar:(TGNavigationBar *)__unused navigationBar
{
    return TGCurrentNavigationEdgeSize;
}

- (TGPresentationPallete *)palleteForNavigationBar:(TGNavigationBar *)__unused navigationBar
{
    return [TGPresentation current].pallete;
}

- (UIColor *)edgeColorForPallete:(TGPresentationPallete *)pallete
{
    if (pallete.backgroundColor != nil)
        return pallete.backgroundColor;
    return pallete.isDark ? [UIColor blackColor] : [UIColor whiteColor];
}

- (UIColor *)buttonColorForPallete:(TGPresentationPallete *)pallete
{
    return pallete.isDark ? [UIColor whiteColor] : [UIColor blackColor];
}

- (UIColor *)titleColorForPallete:(TGPresentationPallete *)pallete navigationPallete:(TGNavigationBarPallete *)navigationPallete
{
    return navigationPallete.titleColor != nil ? navigationPallete.titleColor : [self buttonColorForPallete:pallete];
}

- (UIImage *)backArrowImageWithColor:(UIColor *)color
{
    return OGCurrentBackArrowImage(color);
}

- (void)adjustGlassView:(OGCurrentGlassView *)__unused glassView forControl:(UIControl *)__unused control
{
}

- (bool)isOwnView:(UIView *)view
{
    return TGCurrentNavigationIsOwnView(view);
}

- (UIView *)backgroundContainer
{
    return _edgeView.superview;
}

- (void)updateEdgeColor:(UIColor *)edgeColor
{
    UIColor *color = edgeColor != nil ? edgeColor : [self edgeColorForPallete:_pallete];
    if (![_edgeView.color isEqual:color])
        _edgeView.color = color;
}

- (void)applyPallete:(TGPresentationPallete *)pallete
{
    _pallete = pallete;
    UIColor *buttonColor = [self buttonColorForPallete:pallete];
    if (_backArrowImage == nil || ![buttonColor isEqual:_buttonColor])
        _backArrowImage = [self backArrowImageWithColor:buttonColor];
    _buttonColor = buttonColor;
    _titleColor = [self titleColorForPallete:pallete navigationPallete:_navigationPallete];
    _edgeView.color = [self edgeColorForPallete:pallete];
}

- (void)navigationBar:(TGNavigationBar *)__unused navigationBar attachToBackgroundContainer:(UIView *)backgroundContainer
{
    if (_edgeView == nil)
    {
        _edgeView = [[OGCurrentEdgeEffectView alloc] initWithFrame:backgroundContainer.bounds];
        _edgeView.edge = OGCurrentEdgeTop;
        [self applyPallete:_pallete];
    }
    [backgroundContainer insertSubview:_edgeView atIndex:0];
}

- (void)navigationBar:(TGNavigationBar *)navigationBar applyPallete:(TGNavigationBarPallete *)pallete
{
    _navigationPallete = pallete;
    [self applyPallete:[self palleteForNavigationBar:navigationBar]];
    [self applyTitleStyleToNavigationBar:navigationBar];
    [navigationBar setNeedsLayout];
}

- (void)applyTitleStyleToNavigationBar:(TGNavigationBar *)navigationBar
{
    OGPlatformApplyNavigationBarTitleStyle(navigationBar, _titleColor, [UIColor clearColor], CGSizeZero, [self titleFont]);
}

- (void)navigationBarWillLayout:(TGNavigationBar *)navigationBar
{
    [self resetAlignmentInView:navigationBar navigationBar:navigationBar];
}

- (void)resetAlignmentInView:(UIView *)view navigationBar:(TGNavigationBar *)navigationBar
{
    for (UIView *child in view.subviews)
    {
        if (child == _edgeView.superview || TGCurrentNavigationIsOwnView(child))
            continue;
        if ([child isKindOfClass:[UIControl class]] && [self existingGlassViewInView:child] != nil)
        {
            if (!CGAffineTransformIsIdentity(child.transform))
                child.transform = CGAffineTransformIdentity;
            continue;
        }
        if (view == navigationBar || TGCurrentNavigationIsSystemContainer(child))
            [self resetAlignmentInView:child navigationBar:navigationBar];
    }
}

- (void)layoutSystemContainersInView:(UIView *)view
{
    for (UIView *child in view.subviews)
    {
        if (child == _edgeView.superview || TGCurrentNavigationIsOwnView(child) || !TGCurrentNavigationIsSystemContainer(child))
            continue;
        [child layoutIfNeeded];
        [self layoutSystemContainersInView:child];
    }
}

- (void)navigationBarDidLayout:(TGNavigationBar *)navigationBar
{
    TGPresentationPallete *pallete = [self palleteForNavigationBar:navigationBar];
    if (pallete != _pallete)
        [self applyPallete:pallete];
    UIEdgeInsets insets = [self sideInsetsForNavigationBar:navigationBar];
    _leadingLimit = insets.left;
    _trailingLimit = navigationBar.bounds.size.width - insets.right;
    [self layoutSystemContainersInView:navigationBar];
    UIView *container = _edgeView.superview;
    if (container != nil)
    {
        CGRect containerBounds = container.bounds;
        CGFloat height = containerBounds.size.height + [self edgeExtensionForNavigationBar:navigationBar];
        _edgeView.frame = CGRectMake(0.0f, 0.0f, containerBounds.size.width, height);
        _edgeView.edgeSize = MIN([self edgeFadeLengthForNavigationBar:navigationBar], height);
        CGFloat opacity = [self edgeOpacityForNavigationBar:navigationBar];
        if (fabs(_edgeView.contentAlpha - opacity) > FLT_EPSILON)
            _edgeView.contentAlpha = opacity;
    }
    [self applyTitleStyleToNavigationBar:navigationBar];
    NSMutableArray *edgeItems = [[NSMutableArray alloc] init];
    [self decorateSubviewsOfView:navigationBar navigationBar:navigationBar edgeItems:edgeItems];
    [self alignEdgeItems:edgeItems navigationBar:navigationBar];
}

- (void)decorateSubviewsOfView:(UIView *)view navigationBar:(TGNavigationBar *)navigationBar edgeItems:(NSMutableArray *)edgeItems
{
    for (UIView *child in [view.subviews copy])
    {
        if (child == _edgeView.superview || TGCurrentNavigationIsOwnView(child))
            continue;
        if (TGCurrentNavigationClassNameContains(child, @"BackIndicator"))
        {
            child.hidden = true;
            continue;
        }
        if (TGCurrentNavigationIsTitleControl(child))
            continue;
        bool controlOrItemView = [child isKindOfClass:[UIControl class]] || TGCurrentNavigationClassNameContains(child, @"NavigationItemButtonView");
        if (controlOrItemView && (TGCurrentNavigationClassNameContains(child, @"NavigationItemButtonView") || TGCurrentNavigationContainsClassFragment(child, @"BackButton", 3)))
        {
            [self decorateBackButton:child navigationBar:navigationBar];
            continue;
        }
        if ([child isKindOfClass:[UIControl class]] && [self isEdgeView:child navigationBar:navigationBar])
        {
            [edgeItems addObject:[self decorateButton:(UIControl *)child navigationBar:navigationBar]];
            continue;
        }
        if (view == navigationBar || TGCurrentNavigationIsSystemContainer(child))
            [self decorateSubviewsOfView:child navigationBar:navigationBar edgeItems:edgeItems];
    }
}

- (bool)isEdgeView:(UIView *)view navigationBar:(TGNavigationBar *)navigationBar
{
    CGFloat barWidth = navigationBar.bounds.size.width;
    if (barWidth < 1.0f || view.hidden || view.alpha < 0.01f)
        return false;
    UIView *superview = view.superview;
    if (superview == nil)
        return false;
    CGRect area = [view convertRect:view.bounds toView:navigationBar];
    CGFloat midX = [superview convertPoint:view.center toView:navigationBar].x;
    bool narrow = area.size.width < barWidth * 0.48f;
    bool nearEdge = midX < barWidth * 0.36f || midX > barWidth * 0.64f;
    return narrow && nearEdge;
}

- (OGCurrentGlassView *)existingGlassViewInView:(UIView *)view
{
    for (UIView *child in view.subviews)
    {
        if (child.tag == TGCurrentNavigationGlassTag && [child isKindOfClass:[OGCurrentGlassView class]])
            return (OGCurrentGlassView *)child;
    }
    return nil;
}

- (OGCurrentGlassView *)glassViewInView:(UIView *)view
{
    OGCurrentGlassView *existing = [self existingGlassViewInView:view];
    if (existing != nil)
        return existing;
    OGCurrentGlassView *glassView = [[OGCurrentGlassView alloc] init];
    glassView.tag = TGCurrentNavigationGlassTag;
    glassView.userInteractionEnabled = false;
    glassView.layer.zPosition = -1.0f;
    [view insertSubview:glassView atIndex:0];
    return glassView;
}

- (CGFloat)rowCenterYInView:(UIView *)view navigationBar:(TGNavigationBar *)navigationBar
{
    CGPoint center = CGPointMake(0.0f, navigationBar.bounds.size.height * 0.5f);
    return [navigationBar convertPoint:center toView:view].y;
}

- (TGCurrentNavigationEdgeItem *)decorateButton:(UIControl *)control navigationBar:(TGNavigationBar *)navigationBar
{
    CGFloat side = OGCurrentNavigationButtonSide;
    [control layoutIfNeeded];
    CGFloat width = MAX(side, control.bounds.size.width);
    CGFloat contentCenterX = control.bounds.size.width * 0.5f;
    UIButton *button = [control isKindOfClass:[UIButton class]] ? (UIButton *)control : nil;
    if (button != nil && (button.currentTitle.length != 0 || button.currentImage != nil))
        [self measureButton:button navigationBar:navigationBar width:&width contentCenterX:&contentCenterX];
    else
        [self measureControl:control navigationBar:navigationBar width:&width contentCenterX:&contentCenterX];

    OGCurrentGlassView *glassView = [self glassViewInView:control];
    [TGCurrentStyle configureGlassView:glassView pallete:_pallete];
    glassView.cornerRadius = side * 0.5f;
    [self adjustGlassView:glassView forControl:control];
    CGFloat centerY = [self rowCenterYInView:control navigationBar:navigationBar];
    glassView.frame = CGRectMake(OGPlatformPixelRound(contentCenterX - width * 0.5f), CGFloor(centerY - side * 0.5f), width, side);
    TGCurrentNavigationEdgeItem *item = [[TGCurrentNavigationEdgeItem alloc] init];
    item->_control = control;
    item->_pillCenterX = contentCenterX;
    item->_pillWidth = width;
    return item;
}

- (void)measureButton:(UIButton *)button navigationBar:(TGNavigationBar *)navigationBar width:(CGFloat *)width contentCenterX:(CGFloat *)contentCenterX
{
    CGFloat side = OGCurrentNavigationButtonSide;
    CGRect contentRect = [button contentRectForBounds:button.bounds];
    NSString *title = button.currentTitle;
    if (title.length != 0)
    {
        UIFont *font = TGMediumSystemFontOfSize(17.0f);
        if (![button.titleLabel.font isEqual:font])
        {
            button.titleLabel.font = font;
            [button setNeedsLayout];
        }
        [button setTitleColor:_buttonColor forState:UIControlStateNormal];
        [button setTitleColor:[_buttonColor colorWithAlphaComponent:0.6f] forState:UIControlStateHighlighted];
        [button setTitleColor:[_buttonColor colorWithAlphaComponent:0.5f] forState:UIControlStateDisabled];
        [button setTitleShadowColor:[UIColor clearColor] forState:UIControlStateNormal];
        CGFloat textWidth = OGPlatformPixelCeil(OGPlatformTextSize(title, font, CGSizeMake(navigationBar.bounds.size.width, side), UILineBreakModeTailTruncation).width);
        CGRect titleRect = [button titleRectForContentRect:contentRect];
        *width = MAX(side, textWidth + TGCurrentNavigationTextInset * 2.0f);
        switch (button.contentHorizontalAlignment)
        {
            case UIControlContentHorizontalAlignmentLeft:
                *contentCenterX = CGRectGetMinX(titleRect) + textWidth * 0.5f;
                break;
            case UIControlContentHorizontalAlignmentRight:
                *contentCenterX = CGRectGetMaxX(titleRect) - textWidth * 0.5f;
                break;
            default:
                *contentCenterX = CGRectGetMidX(titleRect);
                break;
        }
        return;
    }
    *width = MAX(side, button.currentImage.size.width);
    *contentCenterX = CGRectGetMidX([button imageRectForContentRect:contentRect]);
}

- (void)measureControl:(UIControl *)control navigationBar:(TGNavigationBar *)navigationBar width:(CGFloat *)width contentCenterX:(CGFloat *)contentCenterX
{
    CGFloat side = OGCurrentNavigationButtonSide;
    UILabel *label = TGCurrentNavigationFirstLabel(control);
    if (label != nil)
    {
        UIFont *font = TGMediumSystemFontOfSize(17.0f);
        if (![label.font isEqual:font])
        {
            label.font = font;
            [control setNeedsLayout];
        }
        label.textColor = control.enabled ? _buttonColor : [_buttonColor colorWithAlphaComponent:0.5f];
        label.shadowColor = [UIColor clearColor];
    }
    [control layoutIfNeeded];
    if (label != nil)
    {
        CGSize textSize = OGPlatformTextSize(label.text, label.font, CGSizeMake(navigationBar.bounds.size.width, side), UILineBreakModeTailTruncation);
        *width = MAX(side, OGPlatformPixelCeil(textSize.width) + TGCurrentNavigationTextInset * 2.0f);
        *contentCenterX = [self contentCenterXOfView:label textWidth:textSize.width inControl:control];
        return;
    }
    UIImageView *imageView = TGCurrentNavigationFirstImageView(control);
    if (imageView != nil)
    {
        *width = MAX(side, imageView.bounds.size.width);
        *contentCenterX = [self contentCenterXOfView:imageView textWidth:-1.0f inControl:control];
    }
}

- (CGFloat)contentCenterXOfView:(UIView *)contentView textWidth:(CGFloat)textWidth inControl:(UIControl *)control
{
    CGRect frame = [contentView.superview convertRect:contentView.frame toView:control];
    if (textWidth < 0.0f || textWidth >= frame.size.width)
        return CGRectGetMidX(frame);
    UILabel *label = (UILabel *)contentView;
    if (label.textAlignment == NSTextAlignmentCenter)
        return CGRectGetMidX(frame);
    if (label.textAlignment == NSTextAlignmentRight)
        return CGRectGetMaxX(frame) - textWidth * 0.5f;
    return frame.origin.x + textWidth * 0.5f;
}

- (void)alignEdgeItems:(NSArray *)edgeItems navigationBar:(TGNavigationBar *)navigationBar
{
    CGFloat barWidth = navigationBar.bounds.size.width;
    NSMutableArray *leftItems = [[NSMutableArray alloc] init];
    NSMutableArray *rightItems = [[NSMutableArray alloc] init];
    for (TGCurrentNavigationEdgeItem *item in edgeItems)
    {
        UIControl *control = item->_control;
        UIView *superview = control.superview;
        if (superview == nil)
            continue;
        item->_layoutCenterX = [superview convertPoint:control.center toView:navigationBar].x;
        item->_layoutPillCenterX = item->_layoutCenterX + item->_pillCenterX - control.bounds.size.width * 0.5f;
        [(item->_layoutCenterX < barWidth * 0.5f ? leftItems : rightItems) addObject:item];
    }
    [leftItems sortUsingComparator:^NSComparisonResult(TGCurrentNavigationEdgeItem *first, TGCurrentNavigationEdgeItem *second)
    {
        return first->_layoutPillCenterX < second->_layoutPillCenterX ? NSOrderedAscending : (first->_layoutPillCenterX > second->_layoutPillCenterX ? NSOrderedDescending : NSOrderedSame);
    }];
    [rightItems sortUsingComparator:^NSComparisonResult(TGCurrentNavigationEdgeItem *first, TGCurrentNavigationEdgeItem *second)
    {
        return first->_layoutPillCenterX > second->_layoutPillCenterX ? NSOrderedAscending : (first->_layoutPillCenterX < second->_layoutPillCenterX ? NSOrderedDescending : NSOrderedSame);
    }];

    UIEdgeInsets insets = [self sideInsetsForNavigationBar:navigationBar];
    CGFloat leftEdge = insets.left;
    for (TGCurrentNavigationEdgeItem *item in leftItems)
    {
        [self applyOffset:leftEdge - (item->_layoutPillCenterX - item->_pillWidth * 0.5f) toControl:item->_control];
        leftEdge += item->_pillWidth + TGCurrentNavigationButtonSpacing;
    }
    CGFloat rightEdge = barWidth - insets.right;
    for (TGCurrentNavigationEdgeItem *item in rightItems)
    {
        [self applyOffset:rightEdge - (item->_layoutPillCenterX + item->_pillWidth * 0.5f) toControl:item->_control];
        rightEdge -= item->_pillWidth + TGCurrentNavigationButtonSpacing;
    }
    if (leftItems.count != 0)
        _leadingLimit = MAX(_leadingLimit, leftEdge);
    if (rightItems.count != 0)
        _trailingLimit = MIN(_trailingLimit, rightEdge);
}

- (void)applyOffset:(CGFloat)offset toControl:(UIControl *)control
{
    CGAffineTransform transform = CGAffineTransformMakeTranslation(OGPlatformPixelRound(offset), 0.0f);
    if (!CGAffineTransformEqualToTransform(control.transform, transform))
        control.transform = transform;
}

- (UIEdgeInsets)sideInsetsForNavigationBar:(TGNavigationBar *)navigationBar
{
    UIEdgeInsets safeArea = OGPlatformSafeAreaInsets(navigationBar);
    return UIEdgeInsetsMake(0.0f, [self sideInset] + safeArea.left, 0.0f, [self sideInset] + safeArea.right);
}

- (void)decorateBackButton:(UIView *)backButton navigationBar:(TGNavigationBar *)navigationBar
{
    UIView *backContainer = nil;
    for (UIView *child in backButton.subviews)
    {
        if (child.tag == TGCurrentNavigationBackTag)
            backContainer = child;
        else
            child.hidden = true;
    }

    CGFloat side = OGCurrentNavigationButtonSide;
    OGCurrentGlassView *glassView = nil;
    UIImageView *arrowView = nil;
    if (backContainer == nil)
    {
        backContainer = [[UIView alloc] init];
        backContainer.tag = TGCurrentNavigationBackTag;
        backContainer.userInteractionEnabled = false;
        backContainer.backgroundColor = [UIColor clearColor];
        glassView = [[OGCurrentGlassView alloc] init];
        glassView.userInteractionEnabled = false;
        [backContainer addSubview:glassView];
        arrowView = [[UIImageView alloc] init];
        arrowView.contentMode = UIViewContentModeCenter;
        [backContainer addSubview:arrowView];
        [backButton addSubview:backContainer];
    }
    else
    {
        for (UIView *child in backContainer.subviews)
        {
            if ([child isKindOfClass:[OGCurrentGlassView class]])
                glassView = (OGCurrentGlassView *)child;
            else if ([child isKindOfClass:[UIImageView class]])
                arrowView = (UIImageView *)child;
        }
    }

    [TGCurrentStyle configureGlassView:glassView pallete:_pallete];
    glassView.cornerRadius = side * 0.5f;
    arrowView.image = _backArrowImage;

    CGRect barFrame = CGRectMake([self sideInsetsForNavigationBar:navigationBar].left, CGFloor((navigationBar.bounds.size.height - side) * 0.5f), side, side);
    backContainer.frame = [navigationBar convertRect:barFrame toView:backButton];
    glassView.frame = backContainer.bounds;
    if (!backButton.hidden && backButton.alpha > 0.01f)
        _leadingLimit = MAX(_leadingLimit, CGRectGetMaxX(barFrame) + TGCurrentNavigationButtonSpacing);
    arrowView.frame = backContainer.bounds;
    [backButton bringSubviewToFront:backContainer];
    backButton.accessibilityLabel = TGLocalized(@"Common.Back");
}

@end
