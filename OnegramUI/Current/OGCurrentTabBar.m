#import "OGCurrentTabBar.h"
#import "../../OnegramPlatform/OGPlatformInterfaceScale.h"

#import <QuartzCore/QuartzCore.h>
#import <math.h>

#import "OGCurrentAnimation.h"
#import "OGCurrentTabBarLayout.h"

#import "../../OnegramPlatform/OGPlatformGraphics.h"
#import "../../OnegramPlatform/OGPlatformText.h"
#import "../../OnegramPlatform/OGPlatformVersion.h"

static const NSTimeInterval OGCurrentTabBarSelectionDuration = 0.4;
static const NSTimeInterval OGCurrentTabBarLongPressDelay = 0.32;
static const CGFloat OGCurrentTabBarLongPressSlop = 10.0f;
static const CGFloat OGCurrentTabBarLiftedScale = 1.15f;
static const CGFloat OGCurrentTabBarLiftedOutset = 2.0f;
static const CGFloat OGCurrentTabBarMaskOutset = 100.0f;

static CGPathRef OGCurrentTabBarCreateCapsulePath(CGRect rect)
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

static CGPathRef OGCurrentTabBarCreateCutoutPath(CGRect bounds, CGRect hole)
{
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathAddRect(path, NULL, CGRectInset(bounds, -OGCurrentTabBarMaskOutset, -OGCurrentTabBarMaskOutset));
    CGPathRef capsule = OGCurrentTabBarCreateCapsulePath(hole);
    CGPathAddPath(path, NULL, capsule);
    CGPathRelease(capsule);
    return path;
}

static void OGCurrentTabBarSetPath(CAShapeLayer *layer, CGPathRef path, NSTimeInterval duration)
{
    OGCurrentTransitionLayerValue(layer, @"path", (__bridge id)path, duration, OGCurrentCurveSpring, nil);
}

static void OGCurrentTabBarSetFrame(UIView *view, CGRect frame, NSTimeInterval duration)
{
    OGCurrentTransitionLayerValue(view.layer, @"bounds", [NSValue valueWithCGRect:CGRectMake(0.0f, 0.0f, frame.size.width, frame.size.height)], duration, OGCurrentCurveSpring, nil);
    OGCurrentTransitionLayerValue(view.layer, @"position", [NSValue valueWithCGPoint:CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame))], duration, OGCurrentCurveSpring, nil);
}

@implementation OGCurrentTabBarItem
@end

@interface OGCurrentTabBarBadgeView : UIView
{
    UILabel *_label;
}

- (CGSize)updateWithText:(NSString *)text font:(UIFont *)font dark:(BOOL)dark;

@end

@implementation OGCurrentTabBarBadgeView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = NO;
        _label = [[UILabel alloc] init];
        _label.backgroundColor = [UIColor clearColor];
        _label.textColor = [UIColor whiteColor];
        [self addSubview:_label];
    }
    return self;
}

- (CGSize)updateWithText:(NSString *)text font:(UIFont *)font dark:(BOOL)dark
{
    _label.font = font;
    _label.text = text;
    self.backgroundColor = dark ? [UIColor colorWithRed:1.0f green:66.0f / 255.0f blue:69.0f / 255.0f alpha:1.0f] : [UIColor colorWithRed:1.0f green:56.0f / 255.0f blue:60.0f / 255.0f alpha:1.0f];
    CGSize textSize = OGPlatformTextSize(text, font, CGSizeMake(1000.0f, 1000.0f), UILineBreakModeClip);
    CGFloat width = OGPlatformPixelCeil(textSize.width);
    CGFloat height = OGPlatformPixelCeil(textSize.height);
    CGSize size = CGSizeMake(MAX(height + 4.0f, width + 8.0f), height + 4.0f);
    _label.frame = CGRectMake(OGPlatformPixelFloor((size.width - width) * 0.5f), 2.0f, width, height);
    self.layer.cornerRadius = size.height * 0.5f;
    return size;
}

@end

@interface OGCurrentTabBarItemView : UIView
{
    UIImageView *_iconView;
    UIView *_customIconView;
    UILabel *_titleLabel;
    OGCurrentTabBarBadgeView *_badgeView;
    BOOL _showsTitle;
    BOOL _systemLayout;
    UIFont *_badgeFont;
    BOOL _dark;
    NSString *_badge;
}

@property (nonatomic, copy) void (^activated)(void);

- (void)updateWithItem:(OGCurrentTabBarItem *)item selected:(BOOL)selected showsTitle:(BOOL)showsTitle systemLayout:(BOOL)systemLayout titleFont:(UIFont *)titleFont titleColor:(UIColor *)titleColor badgeFont:(UIFont *)badgeFont dark:(BOOL)dark;

@end

@implementation OGCurrentTabBarItemView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        _iconView = [[UIImageView alloc] init];
        [self addSubview:_iconView];
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.adjustsFontSizeToFitWidth = YES;
        [self addSubview:_titleLabel];
    }
    return self;
}

- (void)updateWithItem:(OGCurrentTabBarItem *)item selected:(BOOL)selected showsTitle:(BOOL)showsTitle systemLayout:(BOOL)systemLayout titleFont:(UIFont *)titleFont titleColor:(UIColor *)titleColor badgeFont:(UIFont *)badgeFont dark:(BOOL)dark
{
    UIView *customIconView = selected ? item.selectedIconView : item.iconView;
    if (_customIconView != customIconView)
    {
        if (_customIconView.superview == self)
            [_customIconView removeFromSuperview];
        _customIconView = customIconView;
        if (_customIconView != nil)
        {
            _customIconView.userInteractionEnabled = NO;
            [self insertSubview:_customIconView aboveSubview:_iconView];
        }
    }
    _iconView.hidden = _customIconView != nil;
    _iconView.image = selected && item.selectedImage != nil ? item.selectedImage : item.image;
    _titleLabel.text = item.title.length != 0 ? item.title : @" ";
    _titleLabel.font = titleFont;
    _titleLabel.textColor = titleColor;
    _titleLabel.hidden = !showsTitle;
    _showsTitle = showsTitle;
    _systemLayout = systemLayout;
    _badgeFont = badgeFont;
    _dark = dark;
    _badge = [item.badge copy];
    if (_badge.length != 0)
    {
        if (_badgeView == nil)
        {
            _badgeView = [[OGCurrentTabBarBadgeView alloc] init];
            [self addSubview:_badgeView];
        }
    }
    else
    {
        [_badgeView removeFromSuperview];
        _badgeView = nil;
    }
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = item.title;
    self.accessibilityValue = _badge.length != 0 ? _badge : nil;
    [self setNeedsLayout];
}

- (BOOL)accessibilityActivate
{
    if (_activated == nil)
        return NO;
    _activated();
    return YES;
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGSize size = self.bounds.size;
    CGSize iconSize = _customIconView != nil ? _customIconView.bounds.size : _iconView.image.size;
    CGFloat iconY;
    CGFloat badgeOffsetY = 0.0f;
    CGFloat regularY = _systemLayout ? OGPlatformPixelFloor(20.0f - iconSize.height * 0.5f) : 3.0f;
    if (_showsTitle)
        iconY = regularY;
    else
    {
        iconY = (CGFloat)floor((size.height - iconSize.height) * 0.5f);
        badgeOffsetY = iconY - regularY;
    }
    CGRect iconFrame = CGRectMake((CGFloat)floor((size.width - iconSize.width) * 0.5f), iconY, iconSize.width, iconSize.height);
    _iconView.frame = iconFrame;
    if (_customIconView != nil)
    {
        _customIconView.bounds = CGRectMake(0.0f, 0.0f, iconSize.width, iconSize.height);
        _customIconView.center = CGPointMake(CGRectGetMidX(iconFrame), CGRectGetMidY(iconFrame));
    }

    CGSize titleSize = OGPlatformTextSize(_titleLabel.text, _titleLabel.font, CGSizeMake(CGFLOAT_MAX, 100.0f), UILineBreakModeTailTruncation);
    titleSize = CGSizeMake(OGPlatformPixelCeil(titleSize.width), OGPlatformPixelCeil(titleSize.height));
    CGFloat titleBottomInset = _systemLayout ? 7.0f : 8.0f;
    CGFloat titleTop = MAX(CGRectGetMaxY(iconFrame) + 1.0f, size.height - titleBottomInset - titleSize.height);
    _titleLabel.frame = CGRectMake(1.0f, titleTop, MAX(0.0f, size.width - 2.0f), MIN(titleSize.height, MAX(0.0f, size.height - titleTop)));

    if (_badgeView != nil)
    {
        CGSize badgeSize = [_badgeView updateWithText:_badge font:_badgeFont dark:_dark];
        _badgeView.frame = CGRectMake(MAX(0.0f, MIN(size.width - badgeSize.width, CGRectGetMaxX(iconFrame) - 5.0f)), 2.0f + badgeOffsetY, badgeSize.width, badgeSize.height);
    }
}

@end

@interface OGCurrentTabBar ()
{
    OGCurrentGlassView *_tabsGlassView;
    CAShapeLayer *_selectionLayer;
    UIView *_normalContainer;
    CAShapeLayer *_normalMask;
    UIView *_selectedContainer;
    CAShapeLayer *_selectedMask;
    NSMutableArray *_itemViews;
    NSMutableArray *_selectedItemViews;
    NSMutableArray *_itemFrames;


    BOOL _dragging;
    BOOL _dragCancelled;
    CGFloat _dragStart;
    CGFloat _dragCurrent;
    CGFloat _dragItemLength;
    NSInteger _dragIndex;
    CGPoint _touchStartPoint;
    NSTimer *_longPressTimer;

    NSTimeInterval _pendingDuration;
    BOOL _hasAppliedLayout;
}

@end

@implementation OGCurrentTabBar

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.multipleTouchEnabled = NO;
        _selectedIndex = -1;
        _systemLayout = YES;
        _liftEnabled = YES;
        _glassLevel = OGCurrentGlassLiveAvailable() ? OGCurrentGlassLevelLive : OGCurrentGlassLevelStatic;
        _itemViews = [[NSMutableArray alloc] init];
        _selectedItemViews = [[NSMutableArray alloc] init];
        _itemFrames = [[NSMutableArray alloc] init];

        _tabsGlassView = [[OGCurrentGlassView alloc] init];
        _tabsGlassView.contentView.clipsToBounds = YES;
        [self addSubview:_tabsGlassView];

        _selectionLayer = [[CAShapeLayer alloc] init];
        [_tabsGlassView.contentView.layer addSublayer:_selectionLayer];

        _normalContainer = [[UIView alloc] init];
        _normalContainer.userInteractionEnabled = NO;
        _normalMask = [[CAShapeLayer alloc] init];
        _normalMask.fillRule = kCAFillRuleEvenOdd;
        _normalContainer.layer.mask = _normalMask;
        [_tabsGlassView.contentView addSubview:_normalContainer];

        _selectedContainer = [[UIView alloc] init];
        _selectedContainer.userInteractionEnabled = NO;
        _selectedMask = [[CAShapeLayer alloc] init];
        _selectedContainer.layer.mask = _selectedMask;
        [_tabsGlassView.contentView addSubview:_selectedContainer];


        [self applyGlass];
    }
    return self;
}

- (void)dealloc
{
    [_longPressTimer invalidate];
}

- (void)applyGlass
{
    _tabsGlassView.level = _glassLevel;
    _tabsGlassView.sharpBackdrop = _sharpBackdrop;
    _tabsGlassView.dark = _dark;
    _selectionLayer.fillColor = [UIColor colorWithWhite:_dark ? 1.0f : 0.0f alpha:_dark ? 0.1f : 0.075f].CGColor;
}

- (void)setDark:(BOOL)dark
{
    _dark = dark;
    [self applyGlass];
    [self reloadItemViews];
}

- (void)setGlassLevel:(OGCurrentGlassLevel)glassLevel
{
    _glassLevel = glassLevel;
    [self applyGlass];
}

- (void)setSharpBackdrop:(BOOL)sharpBackdrop
{
    _sharpBackdrop = sharpBackdrop;
    [self applyGlass];
}

- (void)setItems:(NSArray *)items
{
    if (_dragging && ![_items isEqualToArray:items])
    {
        [self invalidateLongPress];
        _dragging = NO;
        _dragCancelled = YES;
        _dragIndex = -1;
    }
    _items = [items copy];
    while (_itemViews.count > _items.count)
    {
        [(UIView *)[_itemViews lastObject] removeFromSuperview];
        [_itemViews removeLastObject];
        [(UIView *)[_selectedItemViews lastObject] removeFromSuperview];
        [_selectedItemViews removeLastObject];
    }
    while (_itemViews.count < _items.count)
    {
        OGCurrentTabBarItemView *itemView = [[OGCurrentTabBarItemView alloc] init];
        [_normalContainer addSubview:itemView];
        [_itemViews addObject:itemView];
        OGCurrentTabBarItemView *selectedItemView = [[OGCurrentTabBarItemView alloc] init];
        selectedItemView.isAccessibilityElement = NO;
        [_selectedContainer addSubview:selectedItemView];
        [_selectedItemViews addObject:selectedItemView];
    }
    if (_selectedIndex >= (NSInteger)_items.count)
        _selectedIndex = -1;
    [self reloadItemViews];
}

- (void)setTitleColor:(UIColor *)titleColor
{
    _titleColor = titleColor;
    [self reloadItemViews];
}

- (void)setSelectedTitleColor:(UIColor *)selectedTitleColor
{
    _selectedTitleColor = selectedTitleColor;
    [self reloadItemViews];
}

- (void)setTitleFont:(UIFont *)titleFont
{
    _titleFont = titleFont;
    [self reloadItemViews];
}

- (void)setSelectedTitleFont:(UIFont *)selectedTitleFont
{
    _selectedTitleFont = selectedTitleFont;
    [self reloadItemViews];
}

- (void)setBadgeFont:(UIFont *)badgeFont
{
    _badgeFont = badgeFont;
    [self reloadItemViews];
}

- (void)setCompact:(BOOL)compact
{
    if (_compact == compact)
        return;
    _compact = compact;
    [self reloadItemViews];
}

- (void)setSystemLayout:(BOOL)systemLayout
{
    if (_systemLayout == systemLayout)
        return;
    _systemLayout = systemLayout;
    [self reloadItemViews];
}

- (BOOL)usesSystemLayout
{
    return _systemLayout && !_compact;
}

- (UIFont *)effectiveTitleFont:(BOOL)selected
{
    UIFont *font = selected ? _selectedTitleFont : _titleFont;
    return font != nil ? font : [UIFont systemFontOfSize:OGInterfaceFontSize(10.0f)];
}

- (UIFont *)effectiveBadgeFont
{
    return _badgeFont != nil ? _badgeFont : [UIFont systemFontOfSize:OGInterfaceFontSize(12.0f)];
}

- (void)reloadItemViews
{
    BOOL systemLayout = [self usesSystemLayout];
    UIColor *titleColor = _titleColor != nil ? _titleColor : (_dark ? [UIColor whiteColor] : [UIColor blackColor]);
    UIColor *selectedTitleColor = _selectedTitleColor != nil ? _selectedTitleColor : titleColor;
    for (NSUInteger index = 0; index < _items.count; index++)
    {
        OGCurrentTabBarItem *item = [_items objectAtIndex:index];
        [(OGCurrentTabBarItemView *)[_itemViews objectAtIndex:index] updateWithItem:item selected:NO showsTitle:!_compact systemLayout:systemLayout titleFont:[self effectiveTitleFont:NO] titleColor:titleColor badgeFont:[self effectiveBadgeFont] dark:_dark];
        [(OGCurrentTabBarItemView *)[_selectedItemViews objectAtIndex:index] updateWithItem:item selected:YES showsTitle:!_compact systemLayout:systemLayout titleFont:[self effectiveTitleFont:YES] titleColor:selectedTitleColor badgeFont:[self effectiveBadgeFont] dark:_dark];
        OGCurrentTabBarItemView *itemView = [_itemViews objectAtIndex:index];
        itemView.accessibilityTraits = (NSInteger)index == _selectedIndex ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
        __unsafe_unretained OGCurrentTabBar *tabBar = self;
        itemView.activated = ^
        {
            [tabBar selectItemFromAccessibilityAtIndex:index];
        };
    }
    [self setNeedsLayout];
}

- (void)reloadItems
{
    [self reloadItemViews];
}

- (void)selectItemFromAccessibilityAtIndex:(NSUInteger)index
{
    if (index >= _items.count)
        return;
    [self setSelectedIndex:(NSInteger)index animated:YES];
    [CATransaction flush];
    [_delegate currentTabBar:self didSelectItemAtIndex:index];
}

- (CGFloat)barHeight
{
    if ([self usesSystemLayout])
        return OGCurrentTabBarSystemBarThickness;
    if (_compact)
        return OGCurrentTabBarCompactBarThickness;
    return OGCurrentTabBarItemLength + OGCurrentTabBarInnerInset * 2.0f;
}

- (CGSize)tabsSizeForAvailableWidth:(CGFloat)availableWidth itemFrames:(NSMutableArray *)itemFrames
{
    UIFont *font = [self effectiveTitleFont:NO];
    NSMutableArray *widths = [[NSMutableArray alloc] initWithCapacity:_items.count];
    BOOL systemLayout = [self usesSystemLayout];
    for (OGCurrentTabBarItem *item in _items)
    {
        CGFloat width = OGPlatformTextSize(item.title.length != 0 ? item.title : @" ", font, CGSizeMake(200.0f, 56.0f), UILineBreakModeClip).width;
        width = OGPlatformPixelCeil(width);
        [widths addObject:[NSNumber numberWithDouble:systemLayout ? width : width + 20.0f]];
    }
    if (systemLayout)
        return OGCurrentTabBarSystemItemsLayout(widths, availableWidth, NO, OGPlatformScreenScale(), itemFrames);
    return OGCurrentTabBarItemsLayout(_compact, widths, availableWidth, itemFrames);
}

- (CGSize)sizeThatFits:(CGSize)size
{
    CGFloat availableWidth = [self usesSystemLayout] ? size.width : MIN(500.0f, size.width);
    return [self tabsSizeForAvailableWidth:availableWidth itemFrames:[NSMutableArray array]];
}

- (void)setSelectedIndex:(NSInteger)selectedIndex
{
    [self setSelectedIndex:selectedIndex animated:NO];
}

- (void)setSelectedIndex:(NSInteger)selectedIndex animated:(BOOL)animated
{
    if (selectedIndex >= (NSInteger)_items.count)
        selectedIndex = -1;
    if (_selectedIndex == selectedIndex)
        return;
    _selectedIndex = selectedIndex;
    [self reloadItemViews];
    [self updateWithDuration:animated ? OGCurrentTabBarSelectionDuration : 0.0];
}

- (void)updateWithDuration:(NSTimeInterval)duration
{
    _pendingDuration = duration;
    [self setNeedsLayout];
    [self layoutIfNeeded];
}

- (CGRect)frameForItemAtIndex:(NSUInteger)index
{
    if (index >= _itemViews.count)
        return CGRectZero;
    UIView *itemView = [_itemViews objectAtIndex:index];
    return [self convertRect:itemView.bounds fromView:itemView];
}

- (UIView *)viewForItemAtIndex:(NSUInteger)index
{
    return index < _itemViews.count ? [_itemViews objectAtIndex:index] : nil;
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    NSTimeInterval duration = _hasAppliedLayout ? _pendingDuration : 0.0;
    _pendingDuration = 0.0;
    _hasAppliedLayout = YES;

    CGRect bounds = self.bounds;
    [_itemFrames removeAllObjects];
    CGSize tabsSize = [self tabsSizeForAvailableWidth:bounds.size.width itemFrames:_itemFrames];

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _tabsGlassView.frame = CGRectMake(0.0f, 0.0f, tabsSize.width, tabsSize.height);
    _tabsGlassView.cornerRadius = tabsSize.height * 0.5f;
    _normalContainer.frame = _tabsGlassView.contentView.bounds;
    _selectedContainer.frame = _tabsGlassView.contentView.bounds;
    _normalMask.frame = _normalContainer.bounds;
    _selectedMask.frame = _selectedContainer.bounds;
    _selectionLayer.frame = _tabsGlassView.contentView.bounds;
    [CATransaction commit];

    BOOL lifted = _dragging && _liftEnabled;
    for (NSUInteger index = 0; index < _itemViews.count && index < _itemFrames.count; index++)
    {
        CGRect itemFrame = [(NSValue *)[_itemFrames objectAtIndex:index] CGRectValue];
        UIView *itemView = [_itemViews objectAtIndex:index];
        UIView *selectedItemView = [_selectedItemViews objectAtIndex:index];
        OGCurrentTabBarSetFrame(itemView, itemFrame, duration);
        OGCurrentTabBarSetFrame(selectedItemView, itemFrame, duration);
        CGFloat scale = lifted ? OGCurrentTabBarLiftedScale : 1.0f;
        OGCurrentTransitionLayerValue(selectedItemView.layer, @"transform", [NSValue valueWithCATransform3D:CATransform3DMakeScale(scale, scale, 1.0f)], duration, OGCurrentCurveSpring, nil);
    }

    BOOL hasSelection = _dragging || (_selectedIndex >= 0 && _selectedIndex < (NSInteger)_itemFrames.count);
    CGRect selectedItemFrame = (_selectedIndex >= 0 && _selectedIndex < (NSInteger)_itemFrames.count) ? [(NSValue *)[_itemFrames objectAtIndex:(NSUInteger)_selectedIndex] CGRectValue] : CGRectZero;
    CGRect selectionFrame = OGCurrentTabBarLensSelectionFrame(tabsSize, _selectedIndex >= 0 && _selectedIndex < (NSInteger)_itemFrames.count, selectedItemFrame, _dragging, _dragCurrent, _dragItemLength);
    CGRect lensFrame = CGRectInset(selectionFrame, OGCurrentTabBarInnerInset, OGCurrentTabBarInnerInset);
    if (lifted)
        lensFrame = CGRectInset(lensFrame, -OGCurrentTabBarLiftedOutset, -OGCurrentTabBarLiftedOutset);

    CGPathRef lensPath = OGCurrentTabBarCreateCapsulePath(lensFrame);
    CGPathRef cutoutPath = OGCurrentTabBarCreateCutoutPath(_normalContainer.bounds, lensFrame);
    OGCurrentTabBarSetPath(_selectionLayer, lensPath, duration);
    OGCurrentTabBarSetPath(_selectedMask, lensPath, duration);
    OGCurrentTabBarSetPath(_normalMask, cutoutPath, duration);
    CGPathRelease(lensPath);
    CGPathRelease(cutoutPath);
    _selectionLayer.hidden = !hasSelection;
    _selectedContainer.hidden = !hasSelection;
}

- (void)invalidateLongPress
{
    [_longPressTimer invalidate];
    _longPressTimer = nil;
}

- (void)longPressTimerFired
{
    _longPressTimer = nil;
    if (!_dragging)
        return;
    NSInteger index = _dragIndex;
    _dragging = NO;
    _dragCancelled = YES;
    [self updateWithDuration:OGCurrentTabBarSelectionDuration];
    if (index >= 0)
        [_delegate currentTabBar:self didLongPressItemAtIndex:(NSUInteger)index];
}

- (NSInteger)itemIndexAtTabsPoint:(CGPoint)point
{
    return OGCurrentTabBarItemIndexAtPoint(point, _itemFrames);
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event
{
    UITouch *touch = [touches anyObject];
    CGPoint location = [touch locationInView:self];
    _touchStartPoint = location;
    _dragCancelled = NO;
    if (!CGRectContainsPoint(_tabsGlassView.frame, location) || _itemFrames.count == 0)
    {
        [super touchesBegan:touches withEvent:event];
        return;
    }
    CGPoint tabsPoint = [self convertPoint:location toView:_tabsGlassView.contentView];
    NSInteger index = [self itemIndexAtTabsPoint:tabsPoint];
    if (index < 0)
        return;
    CGRect itemFrame = [(NSValue *)[_itemFrames objectAtIndex:(NSUInteger)index] CGRectValue];
    _dragging = YES;
    _dragIndex = index;
    _dragStart = CGRectGetMinX(itemFrame) - OGCurrentTabBarInnerInset;
    _dragCurrent = _dragStart;
    _dragItemLength = itemFrame.size.width;
    [self invalidateLongPress];
    _longPressTimer = [NSTimer timerWithTimeInterval:OGCurrentTabBarLongPressDelay target:self selector:@selector(longPressTimerFired) userInfo:nil repeats:NO];
    [[NSRunLoop mainRunLoop] addTimer:_longPressTimer forMode:NSRunLoopCommonModes];
    [self updateWithDuration:OGCurrentTabBarSelectionDuration];
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event
{
    UITouch *touch = [touches anyObject];
    CGPoint location = [touch locationInView:self];
    if (!_dragging)
    {
        [super touchesMoved:touches withEvent:event];
        return;
    }
    CGFloat dx = location.x - _touchStartPoint.x;
    CGFloat dy = location.y - _touchStartPoint.y;
    if ((CGFloat)sqrt(dx * dx + dy * dy) > OGCurrentTabBarLongPressSlop)
        [self invalidateLongPress];
    _dragCurrent = _dragStart + dx;
    NSInteger index = [self itemIndexAtTabsPoint:[self convertPoint:location toView:_tabsGlassView.contentView]];
    if (index >= 0)
        _dragIndex = index;
    [self updateWithDuration:0.0];
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event
{
    [self invalidateLongPress];
    if (!_dragging)
    {
        if (!_dragCancelled)
            [super touchesEnded:touches withEvent:event];
        _dragCancelled = NO;
        return;
    }
    NSInteger index = _dragIndex;
    _dragging = NO;
    if (index >= 0 && index < (NSInteger)_items.count)
    {
        _selectedIndex = index;
        [self reloadItemViews];
        [self updateWithDuration:OGCurrentTabBarSelectionDuration];
        [CATransaction flush];
        [_delegate currentTabBar:self didSelectItemAtIndex:(NSUInteger)index];
    }
    else
        [self updateWithDuration:OGCurrentTabBarSelectionDuration];
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event
{
    [self invalidateLongPress];
    _dragCancelled = NO;
    if (!_dragging)
    {
        [super touchesCancelled:touches withEvent:event];
        return;
    }
    _dragging = NO;
    [self updateWithDuration:OGCurrentTabBarSelectionDuration];
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    if (!self.userInteractionEnabled || self.hidden || self.alpha < 0.01f)
        return nil;
    if (CGRectContainsPoint(_tabsGlassView.frame, point))
        return self;
    return nil;
}

- (NSInteger)accessibilityElementCount
{
    return (NSInteger)_itemViews.count;
}

- (id)accessibilityElementAtIndex:(NSInteger)index
{
    if (index >= 0 && index < (NSInteger)_itemViews.count)
        return [_itemViews objectAtIndex:(NSUInteger)index];
    return nil;
}

- (NSInteger)indexOfAccessibilityElement:(id)element
{
    NSUInteger index = [_itemViews indexOfObject:element];
    return index != NSNotFound ? (NSInteger)index : NSNotFound;
}

@end
