#import "TGInterfacePreviewController.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGViewController.h"

#import "TGPresentation.h"
#import "TGPresentationPallete.h"

#import "../OnegramPlatform/OGPlatformUIKit.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"

static const NSTimeInterval TGInterfacePreviewZoomDuration = 0.4;
static const NSTimeInterval TGInterfacePreviewStepDuration = 0.3;
static NSString *const TGInterfacePreviewAnimationKey = @"onegramInterfacePreview";
static const CGFloat TGInterfacePreviewCompactHeight = 480.0f;
const CGFloat TGInterfacePreviewHeaderHeight = 44.0f;
static const CGFloat TGInterfacePreviewHeaderSpacing = 8.0f;
static const CGFloat TGInterfacePreviewHeaderButtonPadding = 4.0f;
static const CGFloat TGInterfacePreviewProgressHeight = 3.0f;
static const CGFloat TGInterfacePreviewProgressSpacing = 4.0f;
const CGFloat TGInterfacePreviewContentMaximumWidth = 480.0f;
static const CGFloat TGInterfacePreviewGap = 12.0f;
static const CGFloat TGInterfacePreviewSideInset = 24.0f;
static const CGFloat TGInterfacePreviewMinimumHeight = 60.0f;
const CGFloat TGInterfacePreviewButtonHeight = 48.0f;

UIColor *TGInterfacePreviewBlend(UIColor *base, UIColor *overlay, CGFloat amount)
{
    uint32_t baseColor = TGColorHexCode(base);
    uint32_t overlayColor = TGColorHexCode(overlay);
    uint32_t result = 0;
    for (int shift = 0; shift <= 16; shift += 8)
    {
        CGFloat from = (CGFloat)((baseColor >> shift) & 0xff);
        CGFloat to = (CGFloat)((overlayColor >> shift) & 0xff);
        result |= (uint32_t)lroundf((float)(from + (to - from) * amount)) << shift;
    }
    return UIColorRGB(result);
}

UIColor *TGInterfacePreviewContrastColor(UIColor *color)
{
    uint32_t rgb = TGColorHexCode(color);
    CGFloat luminance = 0.299f * ((rgb >> 16) & 0xff) + 0.587f * ((rgb >> 8) & 0xff) + 0.114f * (rgb & 0xff);
    return luminance > 186.0f ? [UIColor blackColor] : [UIColor whiteColor];
}

UIImage *TGInterfacePreviewGlyph(bool checked, CGFloat side, UIColor *color)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextSetLineWidth(context, side / 7.0f);
    if (checked)
    {
        CGContextMoveToPoint(context, side * 0.12f, side * 0.54f);
        CGContextAddLineToPoint(context, side * 0.38f, side * 0.80f);
        CGContextAddLineToPoint(context, side * 0.88f, side * 0.22f);
    }
    else
    {
        CGContextMoveToPoint(context, side * 0.5f, side * 0.14f);
        CGContextAddLineToPoint(context, side * 0.5f, side * 0.86f);
        CGContextMoveToPoint(context, side * 0.14f, side * 0.5f);
        CGContextAddLineToPoint(context, side * 0.86f, side * 0.5f);
    }
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

UILabel *TGInterfacePreviewLabel(UIFont *font)
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = font;
    label.textAlignment = NSTextAlignmentCenter;
    label.userInteractionEnabled = false;
    return label;
}

@interface TGInterfacePreviewController ()
{
    __weak UIWindow *_previewWindow;
    dispatch_block_t _completion;
    CGRect _previewFrame;
    CGRect _previewContentFrame;
    NSArray *_coverViews;
    UIView *_swipeView;
    NSArray *_progressViews;
    bool _continuesPreview;
}

@end

@implementation TGInterfacePreviewController

- (instancetype)initWithPreviewWindow:(UIWindow *)previewWindow completion:(dispatch_block_t)completion
{
    self = [super init];
    if (self != nil)
    {
        _previewWindow = previewWindow;
        _completion = [completion copy];
        self.wantsFullScreenLayout = true;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applicationDidBecomeActive) name:UIApplicationDidBecomeActiveNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self name:UIApplicationDidBecomeActiveNotification object:nil];
}

- (void)applicationDidBecomeActive
{
    if (_presented && !_finished)
        [self applyPreviewTransformAnimated:false duration:0.0];
}

- (TGPresentationPallete *)pallete
{
    return TGPresentation.current.pallete;
}

- (TGInterfacePreviewFocus)previewFocus
{
    return TGInterfacePreviewFocusScreen;
}

- (CGFloat)layoutPanelContentsForWidth:(CGFloat)__unused width
{
    return 0.0f;
}

- (UIColor *)backdropColor
{
    TGPresentationPallete *pallete = [self pallete];
    return TGInterfacePreviewBlend(pallete.backgroundColor, pallete.textColor, pallete.isDark ? 0.14f : 0.09f);
}

- (UIColor *)panelColor
{
    TGPresentationPallete *pallete = [self pallete];
    return pallete.isDark ? TGInterfacePreviewBlend(pallete.backgroundColor, pallete.textColor, 0.07f) : pallete.backgroundColor;
}

- (TGModernButton *)headerButtonWithAlignment:(UIControlContentHorizontalAlignment)alignment
{
    TGModernButton *button = [[TGModernButton alloc] init];
    button.modernHighlight = true;
    button.titleLabel.font = TGSystemFontOfSize(16.0f);
    button.contentHorizontalAlignment = alignment;
    [self.view addSubview:button];
    return button;
}

- (void)addSwipeWithDirection:(UISwipeGestureRecognizerDirection)direction action:(SEL)action
{
    UISwipeGestureRecognizer *recognizer = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:action];
    recognizer.direction = direction;
    [_swipeView addGestureRecognizer:recognizer];
}

- (void)loadView
{
    [super loadView];
    self.view.backgroundColor = [UIColor clearColor];
    self.view.opaque = false;

    NSMutableArray *coverViews = [[NSMutableArray alloc] init];
    for (int index = 0; index < 4; index++)
    {
        UIView *coverView = [[UIView alloc] init];
        [self.view addSubview:coverView];
        [coverViews addObject:coverView];
    }
    _coverViews = coverViews;

    _swipeView = [[UIView alloc] init];
    _swipeView.backgroundColor = [UIColor clearColor];
    [self.view addSubview:_swipeView];

    _titleLabel = TGInterfacePreviewLabel(TGBoldSystemFontOfSize(17.0f));
    _titleLabel.adjustsFontSizeToFitWidth = true;
    OGPlatformSetLabelMinimumScaleFactor(_titleLabel, 0.7f);
    [self.view addSubview:_titleLabel];
    _leadingButton = [self headerButtonWithAlignment:UIControlContentHorizontalAlignmentLeft];
    _trailingButton = [self headerButtonWithAlignment:UIControlContentHorizontalAlignmentRight];

    _panelView = [[UIView alloc] init];
    [self.view addSubview:_panelView];

    _nextButton = [UIButton buttonWithType:UIButtonTypeCustom];
    _nextButton.layer.cornerRadius = 10.0f;
    _nextButton.titleLabel.font = TGMediumSystemFontOfSize(17.0f);
    [_panelView addSubview:_nextButton];

    self.view.alpha = 0.0f;
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self layoutViews];
    if (_presented && !_finished)
        [self applyPreviewTransformAnimated:false duration:0.0];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if (_presented || _continuesPreview)
        return;
    _presented = true;
    [self layoutViews];
    [self applyPreviewTransformAnimated:true duration:TGInterfacePreviewZoomDuration];
    [UIView animateWithDuration:TGInterfacePreviewZoomDuration delay:0.0 options:UIViewAnimationOptionCurveEaseInOut animations:^
    {
        self.view.alpha = 1.0f;
    } completion:nil];
}

- (void)applyColors
{
    TGPresentationPallete *pallete = [self pallete];
    UIColor *backdropColor = [self backdropColor];
    for (UIView *coverView in _coverViews)
        coverView.backgroundColor = backdropColor;
    _panelView.backgroundColor = [self panelColor];
    _titleLabel.textColor = pallete.textColor;
    [_leadingButton setTitleColor:pallete.accentColor forState:UIControlStateNormal];
    [_trailingButton setTitleColor:pallete.accentColor forState:UIControlStateNormal];
    _nextButton.backgroundColor = pallete.accentColor;
    [_nextButton setTitleColor:pallete.accentContrastColor forState:UIControlStateNormal];
    [_nextButton setTitleColor:[pallete.accentContrastColor colorWithAlphaComponent:0.5f] forState:UIControlStateHighlighted];
}

- (void)reloadProgressWithStepCount:(NSUInteger)stepCount stepIndex:(NSUInteger)stepIndex
{
    TGPresentationPallete *pallete = [self pallete];
    for (UIView *view in _progressViews)
        [view removeFromSuperview];
    NSMutableArray *progressViews = [[NSMutableArray alloc] initWithCapacity:stepCount];
    for (NSUInteger index = 0; index < stepCount; index++)
    {
        UIView *view = [[UIView alloc] init];
        view.userInteractionEnabled = false;
        view.layer.cornerRadius = TGInterfacePreviewProgressHeight / 2.0f;
        view.backgroundColor = index <= stepIndex ? pallete.accentColor : [pallete.textColor colorWithAlphaComponent:0.15f];
        [self.view addSubview:view];
        [progressViews addObject:view];
    }
    _progressViews = progressViews;
}

- (void)updateLayoutAnimated
{
    if (!_presented)
    {
        [self layoutViews];
        return;
    }
    [self layoutPanelContentsForWidth:_panelView.bounds.size.width];
    [self layoutHeader];
    [UIView animateWithDuration:TGInterfacePreviewStepDuration delay:0.0 options:UIViewAnimationOptionCurveEaseInOut | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^
    {
        [self layoutViews];
    } completion:nil];
    [self applyPreviewTransformAnimated:true duration:TGInterfacePreviewStepDuration];
}

#pragma mark - Layout

- (bool)compactLayout
{
    return MAX(self.view.bounds.size.width, self.view.bounds.size.height) <= TGInterfacePreviewCompactHeight;
}

- (bool)sideBySideLayout
{
    CGSize size = self.view.bounds.size;
    return size.width > size.height && !TGIsPad();
}

- (UIEdgeInsets)screenInsets
{
    UIEdgeInsets insets = [TGViewController safeAreaInsetForOrientation:[self sideBySideLayout] ? UIInterfaceOrientationLandscapeLeft : UIInterfaceOrientationPortrait];
    insets.top = MAX(insets.top, 20.0f);
    return insets;
}

- (CGFloat)panelWidth
{
    CGFloat width = self.view.bounds.size.width;
    return [self sideBySideLayout] ? CGFloor(width / 2.0f) : width;
}

- (CGFloat)widthOfHeaderButton:(UIButton *)button
{
    return CGCeil([[button titleForState:UIControlStateNormal] sizeWithFont:button.titleLabel.font].width) + TGInterfacePreviewHeaderButtonPadding;
}

- (CGFloat)layoutHeader
{
    UIEdgeInsets insets = [self screenInsets];
    CGFloat leadingInset = [self sideBySideLayout] ? insets.left : 0.0f;
    CGFloat areaWidth = ([self sideBySideLayout] ? self.view.bounds.size.width - [self panelWidth] : self.view.bounds.size.width) - leadingInset;
    CGFloat contentWidth = MIN(areaWidth - 32.0f, TGInterfacePreviewContentMaximumWidth);
    CGFloat left = leadingInset + CGFloor((areaWidth - contentWidth) / 2.0f);
    CGFloat backWidth = [self widthOfHeaderButton:_leadingButton];
    CGFloat skipWidth = [self widthOfHeaderButton:_trailingButton];
    _leadingButton.frame = CGRectMake(left, insets.top, backWidth, TGInterfacePreviewHeaderHeight);
    _trailingButton.frame = CGRectMake(left + contentWidth - skipWidth, insets.top, skipWidth, TGInterfacePreviewHeaderHeight);

    CGFloat titleMinimumX = left + (_leadingButton.hidden ? 0.0f : backWidth + TGInterfacePreviewHeaderSpacing);
    CGFloat titleMaximumX = left + contentWidth - skipWidth - TGInterfacePreviewHeaderSpacing;
    CGFloat titleWidth = MIN(CGCeil([_titleLabel.text sizeWithFont:_titleLabel.font].width), titleMaximumX - titleMinimumX);
    CGFloat titleLeft = MAX(titleMinimumX, MIN(titleMaximumX - titleWidth, left + CGFloor((contentWidth - titleWidth) / 2.0f)));
    _titleLabel.frame = CGRectMake(titleLeft, insets.top, titleWidth, TGInterfacePreviewHeaderHeight);

    CGFloat progressTop = insets.top + TGInterfacePreviewHeaderHeight;
    NSUInteger count = _progressViews.count;
    CGFloat progressWidth = count == 0 ? 0.0f : (contentWidth - TGInterfacePreviewProgressSpacing * (count - 1)) / count;
    for (NSUInteger index = 0; index < count; index++)
        ((UIView *)_progressViews[index]).frame = CGRectMake(left + (progressWidth + TGInterfacePreviewProgressSpacing) * index, progressTop, progressWidth, TGInterfacePreviewProgressHeight);
    return progressTop + TGInterfacePreviewProgressHeight + TGInterfacePreviewGap;
}

- (void)layoutPreviewInArea:(CGRect)area
{
    CGSize contentSize = [self previewContentSize];
    TGInterfacePreviewFocus focus = [self previewFocus];
    CGFloat widthScale = (area.size.width - TGInterfacePreviewSideInset * 2.0f) / contentSize.width;
    CGFloat heightScale = (area.size.height - TGInterfacePreviewGap) / contentSize.height;
    CGFloat scale = MIN(1.0f, focus == TGInterfacePreviewFocusScreen ? MIN(widthScale, heightScale) : widthScale);
    CGSize scaledSize = CGSizeMake(CGFloor(contentSize.width * scale), CGFloor(contentSize.height * scale));
    CGFloat left = area.origin.x + CGFloor((area.size.width - scaledSize.width) / 2.0f);
    CGFloat top = area.origin.y;
    CGFloat available = area.size.height - TGInterfacePreviewGap;
    if (scaledSize.height <= available)
        top += CGFloor((available - scaledSize.height) / 2.0f);
    else if (focus == TGInterfacePreviewFocusCenter)
        top += CGFloor((available - scaledSize.height) / 2.0f);
    else if (focus == TGInterfacePreviewFocusBottom)
        top = CGRectGetMaxY(area) - TGInterfacePreviewGap - scaledSize.height;
    _previewContentFrame = CGRectMake(left, top, scaledSize.width, scaledSize.height);
    _previewFrame = CGRectIntersection(_previewContentFrame, area);
}

- (void)layoutViews
{
    if (!self.isViewLoaded)
        return;

    CGSize size = self.view.bounds.size;
    CGFloat panelWidth = [self panelWidth];
    CGFloat panelHeight = [self layoutPanelContentsForWidth:panelWidth];
    CGFloat areaTop = [self layoutHeader];
    CGRect area = CGRectZero;
    if ([self sideBySideLayout])
    {
        CGFloat left = [self screenInsets].left;
        _panelView.frame = CGRectMake(size.width - panelWidth, 0.0f, panelWidth, size.height);
        area = CGRectMake(left, areaTop, size.width - panelWidth - left, MAX(TGInterfacePreviewMinimumHeight, size.height - areaTop));
    }
    else
    {
        _panelView.frame = CGRectMake(0.0f, size.height - panelHeight, panelWidth, panelHeight);
        area = CGRectMake(0.0f, areaTop, size.width, MAX(TGInterfacePreviewMinimumHeight, size.height - panelHeight - areaTop));
    }
    OGPlatformApplyRoundedViewShadow(_panelView, [UIColor blackColor], 0.16f, 8.0f, CGSizeZero, 1.0f);
    _swipeView.frame = area;
    [self layoutPreviewInArea:area];

    CGRect hole = _previewFrame;
    ((UIView *)_coverViews[0]).frame = CGRectMake(0.0f, 0.0f, size.width, CGRectGetMinY(hole));
    ((UIView *)_coverViews[1]).frame = CGRectMake(0.0f, CGRectGetMaxY(hole), size.width, MAX(0.0f, size.height - CGRectGetMaxY(hole)));
    ((UIView *)_coverViews[2]).frame = CGRectMake(0.0f, CGRectGetMinY(hole), CGRectGetMinX(hole), hole.size.height);
    ((UIView *)_coverViews[3]).frame = CGRectMake(CGRectGetMaxX(hole), CGRectGetMinY(hole), MAX(0.0f, size.width - CGRectGetMaxX(hole)), hole.size.height);
}

- (CGRect)previewContentRect
{
    CGRect bounds = _previewWindow.bounds;
    UIApplication *application = [UIApplication sharedApplication];
    if (iosMajorVersion() >= 7 || application.statusBarHidden)
        return bounds;

    CGRect statusBarFrame = CGRectIntersection(application.statusBarFrame, bounds);
    if (CGRectIsEmpty(statusBarFrame))
        return bounds;
    bool horizontal = statusBarFrame.size.width >= statusBarFrame.size.height;
    CGRectEdge edge = CGRectMinYEdge;
    if (horizontal)
        edge = CGRectGetMinY(statusBarFrame) <= CGRectGetMinY(bounds) ? CGRectMinYEdge : CGRectMaxYEdge;
    else
        edge = CGRectGetMinX(statusBarFrame) <= CGRectGetMinX(bounds) ? CGRectMinXEdge : CGRectMaxXEdge;
    CGRect slice = CGRectZero;
    CGRect remainder = bounds;
    CGRectDivide(bounds, &slice, &remainder, horizontal ? statusBarFrame.size.height : statusBarFrame.size.width, edge);
    return remainder;
}

- (CGSize)previewContentSize
{
    CGSize size = [self.view convertRect:[self previewContentRect] fromView:nil].size;
    return size.width < 1.0f || size.height < 1.0f ? self.view.bounds.size : size;
}

- (void)presentPreviewTransform:(CATransform3D)transform animated:(bool)animated duration:(NSTimeInterval)duration persistent:(bool)persistent
{
    CALayer *layer = _previewWindow.layer;
    if (layer == nil)
        return;
    CABasicAnimation *currentAnimation = (CABasicAnimation *)[layer animationForKey:TGInterfacePreviewAnimationKey];
    if (persistent && currentAnimation != nil && CATransform3DEqualToTransform([currentAnimation.toValue CATransform3DValue], transform))
        return;

    CALayer *presentationLayer = layer.presentationLayer;
    CATransform3D currentTransform = currentAnimation != nil && presentationLayer != nil ? presentationLayer.sublayerTransform : layer.sublayerTransform;
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"sublayerTransform"];
    animation.fromValue = [NSValue valueWithCATransform3D:animated ? currentTransform : transform];
    animation.toValue = [NSValue valueWithCATransform3D:transform];
    animation.duration = animated ? duration : TGInterfacePreviewStepDuration;
    animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    animation.fillMode = kCAFillModeForwards;
    animation.removedOnCompletion = !persistent;
    [layer addAnimation:animation forKey:TGInterfacePreviewAnimationKey];
}

- (void)applyPreviewTransformAnimated:(bool)animated duration:(NSTimeInterval)duration
{
    UIWindow *previewWindow = _previewWindow;
    CGRect contentRect = [self previewContentRect];
    if (previewWindow == nil || CGRectIsEmpty(contentRect) || CGRectIsEmpty(_previewContentFrame))
        return;
    CGRect targetRect = [self.view convertRect:_previewContentFrame toView:nil];
    CGFloat scale = MAX(targetRect.size.width, targetRect.size.height) / MAX(contentRect.size.width, contentRect.size.height);
    CGPoint windowCenter = CGPointMake(CGRectGetMidX(previewWindow.bounds), CGRectGetMidY(previewWindow.bounds));
    CGFloat translationX = CGRectGetMidX(targetRect) - windowCenter.x - scale * (CGRectGetMidX(contentRect) - windowCenter.x);
    CGFloat translationY = CGRectGetMidY(targetRect) - windowCenter.y - scale * (CGRectGetMidY(contentRect) - windowCenter.y);
    [self presentPreviewTransform:CATransform3DConcat(CATransform3DMakeScale(scale, scale, 1.0f), CATransform3DMakeTranslation(translationX, translationY, 0.0f)) animated:animated duration:duration persistent:true];
}

- (void)restorePreviewWindow
{
    _finished = true;
    [_previewWindow.layer removeAnimationForKey:TGInterfacePreviewAnimationKey];
}

- (void)completePreview
{
    self.view.userInteractionEnabled = false;
    dispatch_block_t completion = _completion;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        if (completion != nil)
            completion();
    });
}

- (void)continuePreviewFromController:(TGInterfacePreviewController *)controller
{
    UIWindow *window = controller.view.window;
    UIView *view = self.view;
    _continuesPreview = true;
    window.rootViewController = self;
    [view layoutIfNeeded];
    view.alpha = 1.0f;

    [_coverViews enumerateObjectsUsingBlock:^(UIView *coverView, NSUInteger index, __unused BOOL *stop)
    {
        coverView.frame = ((UIView *)controller->_coverViews[index]).frame;
    }];
    _panelView.frame = controller->_panelView.frame;
    _presented = true;
    [self updateLayoutAnimated];
}

- (void)dismissPreview
{
    self.view.userInteractionEnabled = false;
    dispatch_block_t completion = _completion;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [self presentPreviewTransform:CATransform3DIdentity animated:true duration:TGInterfacePreviewZoomDuration persistent:false];
        [UIView animateWithDuration:TGInterfacePreviewZoomDuration delay:0.0 options:UIViewAnimationOptionCurveEaseInOut animations:^
        {
            self.view.alpha = 0.0f;
        } completion:^(__unused BOOL finished)
        {
            if (completion != nil)
                completion();
        }];
    });
}

@end
