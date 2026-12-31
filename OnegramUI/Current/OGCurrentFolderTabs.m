#import "OGCurrentFolderTabs.h"
#import "../../OnegramPlatform/OGPlatformInterfaceScale.h"

#import <QuartzCore/QuartzCore.h>
#import <math.h>

#import "OGCurrentAnimation.h"

#import "../../OnegramPlatform/OGPlatformGraphics.h"
#import "../../OnegramPlatform/OGPlatformText.h"
#import "../../OnegramPlatform/OGPlatformVersion.h"

const CGFloat OGCurrentFolderTabsHeight = 40.0f;
const CGFloat OGCurrentFolderTabsSideInset = 16.0f;
const CGFloat OGCurrentFolderTabsTopSpacing = 9.0f;
const CGFloat OGCurrentFolderTabsBottomSpacing = 3.0f;

static const CGFloat OGCurrentFolderTabsLensInset = 3.0f;
static const CGFloat OGCurrentFolderTabsItemSideInset = 16.0f;
static const CGFloat OGCurrentFolderTabsBadgeSpacing = 5.0f;
static const CGFloat OGCurrentFolderTabsBadgeOverlap = 2.0f;
static const CGFloat OGConnectedFolderTabsSpacing = 4.0f;
static const CGFloat OGConnectedFolderTabsRadius = 10.0f;
static const CGFloat OGCurrentFolderTabsScrollLookahead = 100.0f;
static const NSTimeInterval OGCurrentFolderTabsSelectionDuration = 0.35;
static const NSTimeInterval OGCurrentFolderTabsLongPressDelay = 0.45;

NSArray *OGCurrentFolderTabsFillSlotWidths(NSArray *itemWidths, CGFloat availableWidth, CGFloat paddingAllowance)
{
    NSUInteger count = itemWidths.count;
    if (count == 0)
        return [NSArray array];
    CGFloat totalWidth = 0.0f;
    for (NSNumber *width in itemWidths)
        totalWidth += (CGFloat)[width doubleValue];
    if (totalWidth > availableWidth + paddingAllowance)
        return nil;

    NSMutableArray *exactWidths = [[NSMutableArray alloc] initWithCapacity:count];
    if (totalWidth > availableWidth)
    {
        CGFloat paddingReduction = (totalWidth - availableWidth) / (CGFloat)count;
        for (NSNumber *width in itemWidths)
            [exactWidths addObject:[NSNumber numberWithDouble:[width doubleValue] - paddingReduction]];
    }
    else
    {
        NSArray *sortedWidths = [itemWidths sortedArrayUsingSelector:@selector(compare:)];
        CGFloat remainingWidth = availableWidth;
        NSUInteger remainingCount = count;
        CGFloat commonWidth = availableWidth;
        for (NSNumber *width in [sortedWidths reverseObjectEnumerator])
        {
            commonWidth = remainingWidth / (CGFloat)remainingCount;
            CGFloat itemWidth = (CGFloat)[width doubleValue];
            if (itemWidth <= commonWidth)
                break;
            remainingWidth -= itemWidth;
            remainingCount -= 1;
        }
        for (NSNumber *width in itemWidths)
            [exactWidths addObject:[NSNumber numberWithDouble:MAX((CGFloat)[width doubleValue], commonWidth)]];
    }

    NSMutableArray *slotWidths = [[NSMutableArray alloc] initWithCapacity:count];
    CGFloat exactEdge = 0.0f;
    CGFloat edge = 0.0f;
    for (NSUInteger index = 0; index < count; index++)
    {
        exactEdge += (CGFloat)[[exactWidths objectAtIndex:index] doubleValue];
        CGFloat nextEdge = index == count - 1 ? availableWidth : (CGFloat)round(exactEdge);
        [slotWidths addObject:[NSNumber numberWithDouble:nextEdge - edge]];
        edge = nextEdge;
    }
    return slotWidths;
}

static CGPathRef OGCurrentFolderTabsCreateCapsulePath(CGRect rect)
{
    CGFloat radius = rect.size.height * 0.5f;
    if (rect.size.width < rect.size.height)
        rect.size.width = rect.size.height;
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, CGRectGetMinX(rect) + radius, CGRectGetMinY(rect));
    CGPathAddLineToPoint(path, NULL, CGRectGetMaxX(rect) - radius, CGRectGetMinY(rect));
    CGPathAddArc(path, NULL, CGRectGetMaxX(rect) - radius, CGRectGetMidY(rect), radius, (CGFloat)(-M_PI_2), (CGFloat)M_PI_2, false);
    CGPathAddLineToPoint(path, NULL, CGRectGetMinX(rect) + radius, CGRectGetMaxY(rect));
    CGPathAddArc(path, NULL, CGRectGetMinX(rect) + radius, CGRectGetMidY(rect), radius, (CGFloat)M_PI_2, (CGFloat)(M_PI + M_PI_2), false);
    CGPathCloseSubpath(path);
    return path;
}

static UIColor *OGConnectedFolderTabsMixedColor(UIColor *from, UIColor *to, CGFloat share)
{
    const CGFloat *first = CGColorGetComponents(from.CGColor);
    const CGFloat *second = CGColorGetComponents(to.CGColor);
    if (first == NULL || second == NULL || share >= 1.0f)
        return to;
    if (share <= 0.0f)
        return from;
    BOOL firstMonochrome = CGColorGetNumberOfComponents(from.CGColor) < 4;
    BOOL secondMonochrome = CGColorGetNumberOfComponents(to.CGColor) < 4;
    CGFloat mixed[3];
    for (int index = 0; index < 3; index++)
    {
        CGFloat start = first[firstMonochrome ? 0 : index];
        CGFloat end = second[secondMonochrome ? 0 : index];
        mixed[index] = start + (end - start) * share;
    }
    return [UIColor colorWithRed:mixed[0] green:mixed[1] blue:mixed[2] alpha:1.0f];
}

static CGRect OGCurrentFolderTabsInterpolateRect(CGRect from, CGRect to, CGFloat progress)
{
    return CGRectMake(from.origin.x + (to.origin.x - from.origin.x) * progress, from.origin.y + (to.origin.y - from.origin.y) * progress, from.size.width + (to.size.width - from.size.width) * progress, from.size.height + (to.size.height - from.size.height) * progress);
}

@implementation OGCurrentFolderTab
@end

@interface OGCurrentFolderTabsScrollView : UIScrollView
@end

@implementation OGCurrentFolderTabsScrollView

- (BOOL)touchesShouldCancelInContentView:(UIView *)__unused view
{
    return YES;
}

@end

@class OGCurrentFolderTabItemView;

@interface OGCurrentFolderTabs ()

- (void)itemViewTapped:(OGCurrentFolderTabItemView *)itemView;
- (void)itemViewLongPressed:(OGCurrentFolderTabItemView *)itemView;

@end

@interface OGCurrentFolderTabItemView : UIControl
{
    UILabel *_titleLabel;
    UIView *_badgeView;
    UILabel *_badgeLabel;
    NSTimer *_longPressTimer;
    BOOL _longPressFired;
}

- (void)setSegmentColor:(UIColor *)segmentColor titleColor:(UIColor *)titleColor badgeColor:(UIColor *)badgeColor badgeTextColor:(UIColor *)badgeTextColor;

@property (nonatomic, assign) OGCurrentFolderTabs *owner;
@property (nonatomic) NSUInteger index;

- (CGFloat)updateWithTab:(OGCurrentFolderTab *)tab height:(CGFloat)height titleFont:(UIFont *)titleFont titleColor:(UIColor *)titleColor badgeFont:(UIFont *)badgeFont badgeColor:(UIColor *)badgeColor badgeTextColor:(UIColor *)badgeTextColor;

@end

@implementation OGCurrentFolderTabItemView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.exclusiveTouch = YES;
        self.isAccessibilityElement = YES;
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.userInteractionEnabled = NO;
        [self addSubview:_titleLabel];
    }
    return self;
}

- (void)dealloc
{
    [_longPressTimer invalidate];
}

- (CGFloat)updateWithTab:(OGCurrentFolderTab *)tab height:(CGFloat)height titleFont:(UIFont *)titleFont titleColor:(UIColor *)titleColor badgeFont:(UIFont *)badgeFont badgeColor:(UIColor *)badgeColor badgeTextColor:(UIColor *)badgeTextColor
{
    NSString *title = tab.title != nil ? tab.title : @"";
    _titleLabel.font = titleFont;
    _titleLabel.textColor = titleColor;
    _titleLabel.text = title;
    CGSize titleSize = OGPlatformTextSize(title, titleFont, CGSizeMake(1000.0f, height), UILineBreakModeClip);
    titleSize = CGSizeMake(OGPlatformPixelCeil(titleSize.width), OGPlatformPixelCeil(titleSize.height));
    CGFloat width = OGCurrentFolderTabsItemSideInset;
    _titleLabel.frame = CGRectMake(width, OGPlatformPixelFloor((height - titleSize.height) * 0.5f), titleSize.width, titleSize.height);
    width += titleSize.width;

    if (tab.badge.length != 0)
    {
        if (_badgeView == nil)
        {
            _badgeView = [[UIView alloc] init];
            _badgeView.userInteractionEnabled = NO;
            _badgeLabel = [[UILabel alloc] init];
            _badgeLabel.backgroundColor = [UIColor clearColor];
            [_badgeView addSubview:_badgeLabel];
            [self addSubview:_badgeView];
        }
        _badgeLabel.font = badgeFont;
        _badgeLabel.textColor = badgeTextColor;
        _badgeLabel.text = tab.badge;
        CGSize textSize = OGPlatformTextSize(tab.badge, badgeFont, CGSizeMake(1000.0f, 1000.0f), UILineBreakModeClip);
        textSize = CGSizeMake(OGPlatformPixelCeil(textSize.width), OGPlatformPixelCeil(textSize.height));
        CGSize badgeSize = CGSizeMake(textSize.width + 10.0f, textSize.height + 3.0f);
        badgeSize.width = MAX(badgeSize.width, badgeSize.height);
        width += OGCurrentFolderTabsBadgeSpacing;
        _badgeView.frame = CGRectMake(width, OGPlatformPixelFloor((height - badgeSize.height) * 0.5f), badgeSize.width, badgeSize.height);
        _badgeView.backgroundColor = badgeColor;
        _badgeView.layer.cornerRadius = badgeSize.height * 0.5f;
        _badgeLabel.frame = CGRectMake(OGPlatformPixelFloor((badgeSize.width - textSize.width) * 0.5f), 1.0f + 1.0f / OGPlatformScreenScale(), textSize.width, textSize.height);
        width += badgeSize.width - OGCurrentFolderTabsBadgeOverlap;
    }
    else if (_badgeView != nil)
    {
        [_badgeView removeFromSuperview];
        _badgeView = nil;
        _badgeLabel = nil;
    }

    width += OGCurrentFolderTabsItemSideInset;
    self.accessibilityLabel = title;
    self.accessibilityValue = tab.badge;
    return width;
}

- (void)setSegmentColor:(UIColor *)segmentColor titleColor:(UIColor *)titleColor badgeColor:(UIColor *)badgeColor badgeTextColor:(UIColor *)badgeTextColor
{
    self.backgroundColor = segmentColor;
    _titleLabel.textColor = titleColor;
    _badgeView.backgroundColor = badgeColor;
    _badgeLabel.textColor = badgeTextColor;
}

- (void)invalidateLongPress
{
    [_longPressTimer invalidate];
    _longPressTimer = nil;
}

- (void)longPressTimerFired
{
    _longPressTimer = nil;
    _longPressFired = YES;
    [_owner itemViewLongPressed:self];
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event
{
    [super touchesBegan:touches withEvent:event];
    _longPressFired = NO;
    [self invalidateLongPress];
    _longPressTimer = [NSTimer timerWithTimeInterval:OGCurrentFolderTabsLongPressDelay target:self selector:@selector(longPressTimerFired) userInfo:nil repeats:NO];
    [[NSRunLoop mainRunLoop] addTimer:_longPressTimer forMode:NSRunLoopCommonModes];
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event
{
    [super touchesEnded:touches withEvent:event];
    [self invalidateLongPress];
    if (_longPressFired)
        return;
    UITouch *touch = [touches anyObject];
    if (CGRectContainsPoint(self.bounds, [touch locationInView:self]))
        [_owner itemViewTapped:self];
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event
{
    [super touchesCancelled:touches withEvent:event];
    [self invalidateLongPress];
}

@end

@interface OGCurrentFolderTabs () <UIScrollViewDelegate>
{
    OGCurrentGlassView *_glassView;
    UIView *_clipView;
    OGCurrentFolderTabsScrollView *_scrollView;
    CAShapeLayer *_selectionLayer;
    NSMutableArray *_itemViews;
    NSArray *_selectionFrames;
    NSInteger _switchTargetIndex;
    CGFloat _switchProgress;
    CGSize _laidOutSize;
}

@end

@implementation OGCurrentFolderTabs

@synthesize glassView = _glassView;

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        _selectedIndex = -1;
        _switchTargetIndex = -1;
        _itemViews = [[NSMutableArray alloc] init];
        _selectionFrames = [NSArray array];

        _glassView = [[OGCurrentGlassView alloc] initWithFrame:self.bounds];
        _glassView.userInteractionEnabled = NO;
        [self addSubview:_glassView];

        _clipView = [[UIView alloc] init];
        _clipView.backgroundColor = [UIColor clearColor];
        _clipView.clipsToBounds = YES;
        [self addSubview:_clipView];

        _scrollView = [[OGCurrentFolderTabsScrollView alloc] init];
        _scrollView.backgroundColor = [UIColor clearColor];
        _scrollView.showsHorizontalScrollIndicator = NO;
        _scrollView.showsVerticalScrollIndicator = NO;
        _scrollView.alwaysBounceHorizontal = NO;
        _scrollView.alwaysBounceVertical = NO;
        _scrollView.scrollsToTop = NO;
        _scrollView.delaysContentTouches = NO;
        _scrollView.canCancelContentTouches = YES;
        _scrollView.delegate = self;
        [_clipView addSubview:_scrollView];

        _selectionLayer = [[CAShapeLayer alloc] init];
        [_scrollView.layer insertSublayer:_selectionLayer atIndex:0];
        [self updateColors];
    }
    return self;
}

- (void)dealloc
{
    _scrollView.delegate = nil;
}

- (void)setDark:(BOOL)dark
{
    if (_dark == dark)
        return;
    _dark = dark;
    [self updateColors];
    [self reloadTabsAnimated:NO];
}

- (void)setConnected:(BOOL)connected
{
    if (_connected == connected)
        return;
    _connected = connected;
    _glassView.hidden = connected;
    _selectionLayer.hidden = connected;
    _laidOutSize = CGSizeZero;
    [self setNeedsLayout];
}

- (void)updateColors
{
    UIColor *selectionColor = _dark ? [UIColor colorWithWhite:1.0f alpha:0.1f] : [UIColor colorWithWhite:0.0f alpha:0.075f];
    _selectionLayer.fillColor = selectionColor.CGColor;
}

- (UIColor *)effectiveTitleColor
{
    if (_titleColor != nil)
        return _titleColor;
    return _dark ? [UIColor whiteColor] : [UIColor blackColor];
}

- (UIFont *)effectiveTitleFont
{
    return _titleFont != nil ? _titleFont : [UIFont boldSystemFontOfSize:OGInterfaceFontSize(15.0f)];
}

- (UIFont *)effectiveBadgeFont
{
    return _badgeFont != nil ? _badgeFont : [UIFont boldSystemFontOfSize:OGInterfaceFontSize(12.0f)];
}

- (UIColor *)badgeColorForTab:(OGCurrentFolderTab *)tab
{
    if (tab.badgeAccent)
        return _badgeAccentColor != nil ? _badgeAccentColor : [UIColor colorWithRed:0.0f green:122.0f / 255.0f blue:1.0f alpha:1.0f];
    return _badgeInactiveColor != nil ? _badgeInactiveColor : [UIColor colorWithWhite:0.55f alpha:1.0f];
}

- (void)setTabs:(NSArray *)tabs
{
    [self setTabs:tabs selectedIndex:_selectedIndex animated:NO];
}

- (void)setTabs:(NSArray *)tabs selectedIndex:(NSInteger)selectedIndex animated:(BOOL)animated
{
    _tabs = [tabs copy];
    _selectedIndex = selectedIndex >= 0 && selectedIndex < (NSInteger)_tabs.count ? selectedIndex : -1;
    _switchTargetIndex = -1;
    _switchProgress = 0.0f;
    [self reloadTabsAnimated:animated];
}

- (void)setSelectedIndex:(NSInteger)selectedIndex animated:(BOOL)animated
{
    NSInteger index = selectedIndex >= 0 && selectedIndex < (NSInteger)_tabs.count ? selectedIndex : -1;
    BOOL changed = index != _selectedIndex || _switchTargetIndex >= 0;
    _selectedIndex = index;
    _switchTargetIndex = -1;
    _switchProgress = 0.0f;
    if (!changed)
        return;
    NSTimeInterval duration = animated ? OGCurrentFolderTabsSelectionDuration : 0.0;
    [self updateSelectionWithDuration:duration];
    [self revealLensWithDuration:duration];
    [self updateAccessibilityTraits];
}

- (void)setSwitchProgress:(CGFloat)progress targetIndex:(NSInteger)targetIndex duration:(NSTimeInterval)duration
{
    if (targetIndex < 0 || targetIndex >= (NSInteger)_tabs.count || targetIndex == _selectedIndex)
    {
        _switchTargetIndex = -1;
        _switchProgress = 0.0f;
    }
    else
    {
        _switchTargetIndex = targetIndex;
        _switchProgress = MAX(0.0f, MIN(1.0f, progress));
    }
    [self updateSelectionWithDuration:duration];
    [self revealLensWithDuration:duration];
}

- (CGRect)frameForTabAtIndex:(NSUInteger)index
{
    if (index >= _itemViews.count)
        return CGRectZero;
    UIView *itemView = [_itemViews objectAtIndex:index];
    return [_scrollView convertRect:itemView.frame toView:self];
}

- (CGRect)lensBounds
{
    CGRect bounds = self.bounds;
    if (_connected)
        return CGRectMake(0.0f, 0.0f, bounds.size.width, bounds.size.height);
    return CGRectInset(CGRectMake(0.0f, 0.0f, bounds.size.width, bounds.size.height), OGCurrentFolderTabsLensInset, OGCurrentFolderTabsLensInset);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    if (!CGSizeEqualToSize(_laidOutSize, self.bounds.size))
        [self reloadTabsAnimated:NO];
}

- (void)reloadTabsAnimated:(BOOL)animated
{
    CGRect bounds = self.bounds;
    _laidOutSize = bounds.size;
    _glassView.frame = CGRectMake(0.0f, 0.0f, bounds.size.width, bounds.size.height);
    _glassView.cornerRadius = bounds.size.height * 0.5f;
    CGRect lensBounds = [self lensBounds];
    _clipView.frame = lensBounds;
    _clipView.layer.cornerRadius = _connected ? OGConnectedFolderTabsRadius : lensBounds.size.height * 0.5f;
    CGRect scrollFrame = CGRectMake(0.0f, 0.0f, lensBounds.size.width, lensBounds.size.height);
    if (!CGRectEqualToRect(_scrollView.frame, scrollFrame))
        _scrollView.frame = scrollFrame;

    while (_itemViews.count > _tabs.count)
    {
        [[_itemViews lastObject] removeFromSuperview];
        [_itemViews removeLastObject];
    }
    while (_itemViews.count < _tabs.count)
    {
        OGCurrentFolderTabItemView *itemView = [[OGCurrentFolderTabItemView alloc] init];
        itemView.owner = self;
        [_scrollView addSubview:itemView];
        [_itemViews addObject:itemView];
    }

    CGFloat height = lensBounds.size.height;
    NSMutableArray *itemWidths = [[NSMutableArray alloc] initWithCapacity:_tabs.count];
    for (NSUInteger index = 0; index < _tabs.count; index++)
    {
        OGCurrentFolderTab *tab = [_tabs objectAtIndex:index];
        OGCurrentFolderTabItemView *itemView = [_itemViews objectAtIndex:index];
        itemView.index = index;
        CGFloat width = [itemView updateWithTab:tab height:height titleFont:[self effectiveTitleFont] titleColor:[self effectiveTitleColor] badgeFont:[self effectiveBadgeFont] badgeColor:[self badgeColorForTab:tab] badgeTextColor:_badgeTextColor != nil ? _badgeTextColor : [UIColor whiteColor]];
        [itemWidths addObject:[NSNumber numberWithDouble:width]];
    }

    NSMutableArray *selectionFrames = [[NSMutableArray alloc] initWithCapacity:_tabs.count];
    CGFloat spacing = _connected ? OGConnectedFolderTabsSpacing : 0.0f;
    CGFloat availableWidth = lensBounds.size.width - spacing * (CGFloat)MAX((NSInteger)_tabs.count - 1, 0);
    NSArray *slotWidths = OGCurrentFolderTabsFillSlotWidths(itemWidths, availableWidth, OGCurrentFolderTabsLensInset * 2.0f);
    CGFloat x = 0.0f;
    for (NSUInteger index = 0; index < _tabs.count; index++)
    {
        UIView *itemView = [_itemViews objectAtIndex:index];
        CGFloat itemWidth = (CGFloat)[[itemWidths objectAtIndex:index] doubleValue];
        CGFloat slotWidth = slotWidths != nil ? (CGFloat)[[slotWidths objectAtIndex:index] doubleValue] : itemWidth;
        CGFloat contentOffset = OGPlatformPixelFloor((slotWidth - itemWidth) * 0.5f);
        itemView.frame = _connected ? CGRectMake(x, 0.0f, slotWidth, height) : CGRectMake(x + contentOffset, 0.0f, itemWidth, height);
        itemView.bounds = CGRectMake(_connected ? -contentOffset : 0.0f, 0.0f, itemView.frame.size.width, height);
        [selectionFrames addObject:[NSValue valueWithCGRect:CGRectMake(x, 0.0f, slotWidth, height)]];
        x += slotWidth + spacing;
    }
    x -= _tabs.count != 0 ? spacing : 0.0f;
    _selectionFrames = selectionFrames;
    CGSize contentSize = CGSizeMake(slotWidths != nil ? lensBounds.size.width : x, height);
    if (!CGSizeEqualToSize(_scrollView.contentSize, contentSize))
        _scrollView.contentSize = contentSize;

    NSTimeInterval duration = animated ? OGCurrentFolderTabsSelectionDuration : 0.0;
    [self updateSelectionWithDuration:duration];
    [self revealLensWithDuration:duration];
    [self updateAccessibilityTraits];
}

- (CGRect)selectionFrameAtIndex:(NSInteger)index
{
    if (index < 0 || index >= (NSInteger)_selectionFrames.count)
        return CGRectNull;
    return [(NSValue *)[_selectionFrames objectAtIndex:(NSUInteger)index] CGRectValue];
}

- (CGRect)currentLensFrame
{
    CGRect selectedFrame = [self selectionFrameAtIndex:_selectedIndex];
    if (CGRectIsNull(selectedFrame))
        return CGRectNull;
    CGRect targetFrame = [self selectionFrameAtIndex:_switchTargetIndex];
    if (CGRectIsNull(targetFrame))
        return selectedFrame;
    return OGCurrentFolderTabsInterpolateRect(selectedFrame, targetFrame, _switchProgress);
}

- (void)updateSegmentsWithDuration:(NSTimeInterval)duration
{
    UIColor *segmentColor = _segmentColor != nil ? _segmentColor : [UIColor clearColor];
    UIColor *selectedColor = _selectedSegmentColor != nil ? _selectedSegmentColor : segmentColor;
    UIColor *titleColor = [self effectiveTitleColor];
    UIColor *selectedTitleColor = _selectedTitleColor != nil ? _selectedTitleColor : titleColor;
    CGFloat selectedRadius = [self lensBounds].size.height * 0.5f;
    if (duration > 0.0)
    {
        [UIView beginAnimations:nil context:NULL];
        [UIView setAnimationDuration:duration];
        [UIView setAnimationBeginsFromCurrentState:YES];
    }
    for (NSUInteger index = 0; index < _itemViews.count && index < _tabs.count; index++)
    {
        OGCurrentFolderTabItemView *itemView = [_itemViews objectAtIndex:index];
        CGFloat amount = 0.0f;
        if ((NSInteger)index == _selectedIndex)
            amount = _switchTargetIndex >= 0 ? 1.0f - _switchProgress : 1.0f;
        else if ((NSInteger)index == _switchTargetIndex)
            amount = _switchProgress;
        UIColor *badgeColor = [self badgeColorForTab:[_tabs objectAtIndex:index]];
        UIColor *badgeTextColor = _badgeTextColor != nil ? _badgeTextColor : [UIColor whiteColor];
        [itemView setSegmentColor:OGConnectedFolderTabsMixedColor(segmentColor, selectedColor, amount) titleColor:OGConnectedFolderTabsMixedColor(titleColor, selectedTitleColor, amount) badgeColor:OGConnectedFolderTabsMixedColor(badgeColor, selectedTitleColor, amount) badgeTextColor:OGConnectedFolderTabsMixedColor(badgeTextColor, selectedColor, amount)];
        CGFloat radius = OGConnectedFolderTabsRadius + (selectedRadius - OGConnectedFolderTabsRadius) * amount;
        OGCurrentTransitionLayerValue(itemView.layer, @"cornerRadius", [NSNumber numberWithDouble:radius], duration, OGCurrentCurveSpring, nil);
    }
    if (duration > 0.0)
        [UIView commitAnimations];
}

- (void)updateSelectionWithDuration:(NSTimeInterval)duration
{
    if (_connected)
    {
        [self updateSegmentsWithDuration:duration];
        return;
    }
    CGRect lensFrame = [self currentLensFrame];
    BOOL hidden = CGRectIsNull(lensFrame);
    if (hidden)
    {
        OGCurrentTransitionLayerValue(_selectionLayer, @"opacity", [NSNumber numberWithFloat:0.0f], duration, OGCurrentCurveEaseInOut, nil);
        return;
    }
    CGPathRef path = OGCurrentFolderTabsCreateCapsulePath(lensFrame);
    if (_selectionLayer.path == NULL)
        duration = 0.0;
    OGCurrentTransitionLayerValue(_selectionLayer, @"path", (__bridge id)path, duration, OGCurrentCurveSpring, nil);
    CGPathRelease(path);
    if (_selectionLayer.opacity < 1.0f)
        OGCurrentTransitionLayerValue(_selectionLayer, @"opacity", [NSNumber numberWithFloat:1.0f], duration, OGCurrentCurveEaseInOut, nil);
}

- (void)revealLensWithDuration:(NSTimeInterval)duration
{
    CGRect lensFrame = [self currentLensFrame];
    if (CGRectIsNull(lensFrame))
        return;
    CGRect bounds = _scrollView.bounds;
    CGFloat offset = bounds.origin.x;
    CGFloat width = bounds.size.width;
    if (offset + width - OGCurrentFolderTabsScrollLookahead < CGRectGetMaxX(lensFrame))
        offset = CGRectGetMaxX(lensFrame) - width + OGCurrentFolderTabsScrollLookahead;
    if (offset > CGRectGetMinX(lensFrame) - OGCurrentFolderTabsScrollLookahead)
        offset = CGRectGetMinX(lensFrame) - OGCurrentFolderTabsScrollLookahead;
    offset = MIN(offset, _scrollView.contentSize.width - width);
    offset = MAX(offset, 0.0f);
    if (fabs(offset - bounds.origin.x) < 0.5)
        return;
    bounds.origin.x = OGPlatformPixelRound(offset);
    if (duration > 0.0)
        OGCurrentTransitionLayerValue(_scrollView.layer, @"bounds", [NSValue valueWithCGRect:bounds], duration, OGCurrentCurveSpring, nil);
    else
        _scrollView.contentOffset = bounds.origin;
}

- (void)updateAccessibilityTraits
{
    for (NSUInteger index = 0; index < _itemViews.count; index++)
    {
        UIView *itemView = [_itemViews objectAtIndex:index];
        itemView.accessibilityTraits = (NSInteger)index == _selectedIndex ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
    }
}

- (void)itemViewTapped:(OGCurrentFolderTabItemView *)itemView
{
    [_delegate currentFolderTabs:self didSelectTabAtIndex:itemView.index];
}

- (void)itemViewLongPressed:(OGCurrentFolderTabItemView *)itemView
{
    [_delegate currentFolderTabs:self didLongPressTabAtIndex:itemView.index];
}

@end
