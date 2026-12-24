#import "TGTabBarEditorView.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "TGAppDelegate.h"
#import "TGMainTabsController.h"
#import "TGOnegramSettings.h"
#import "TGPresentation.h"
#import "TGCurrentStyle.h"
#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "../OnegramUI/Current/OGCurrentTabBarLayout.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"
#import <QuartzCore/QuartzCore.h>

static const NSInteger TGTabBarEditorMusic = 5;
static const NSInteger TGTabBarEditorInvalid = -2;
static const CGFloat TGTabBarEditorCaptionHeight = 20.0f;
static const CGFloat TGTabBarEditorTrayHeight = 62.0f;
static const CGFloat TGTabBarEditorSpacing = 14.0f;
static const CGFloat TGTabBarEditorBottom = 8.0f;
static const CGFloat TGTabBarEditorLift = 1.12f;

static NSArray *TGTabBarEditorHiddenOrder(void)
{
    return @[@(TGTabBarEditorMusic), @(TGMainTabsContactsLogicalIndex), @(TGMainTabsCallsLogicalIndex), @(TGMainTabsProfileLogicalIndex)];
}

static void TGTabBarEditorAnimate(NSTimeInterval duration, void (^changes)(void))
{
    [UIView animateWithDuration:duration delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:changes completion:nil];
}

@interface TGTabBarEditorView ()
{
    bool _modern;
    bool _stale;
    bool _applying;
    TGUser *_profile;
    NSMutableArray *_bar;
    NSMutableArray *_tray;
    UIView *_barSurface;
    CAShapeLayer *_trayBorder;
    UILabel *_caption;
    UILabel *_empty;
    UIControl *_moving;
    bool _fromBar;
    NSUInteger _origin;
    CGPoint _grab;
    NSArray *_startBar;
    NSInteger _barGap;
    NSInteger _trayGap;
    UIControl *_target;
}
@end

@implementation TGTabBarEditorView

+ (CGFloat)height
{
    return TGTabBarEditorCaptionHeight + TGTabBarEditorTrayHeight + TGTabBarEditorSpacing + OGCurrentTabBarSystemBarThickness + TGTabBarEditorBottom;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _bar = [NSMutableArray array];
        _tray = [NSMutableArray array];
        _barGap = -1;
        _trayGap = -1;
        _stale = true;
        _outlined = true;
        _trayBorder = [CAShapeLayer layer];
        _trayBorder.fillColor = [UIColor clearColor].CGColor;
        _trayBorder.lineWidth = 1.0f;
        _trayBorder.lineDashPattern = @[@5, @4];
        [self.layer addSublayer:_trayBorder];
        _caption = [[UILabel alloc] init];
        _caption.backgroundColor = [UIColor clearColor];
        _caption.font = TGMediumSystemFontOfSize(12);
        _caption.text = TGLocalized(@"OnegramTabBar.Hidden");
        [self addSubview:_caption];
        _empty = [[UILabel alloc] init];
        _empty.backgroundColor = [UIColor clearColor];
        _empty.font = TGSystemFontOfSize(13);
        _empty.textAlignment = NSTextAlignmentCenter;
        _empty.adjustsFontSizeToFitWidth = true;
        _empty.text = TGLocalized(@"OnegramTabBar.HiddenEmpty");
        [self addSubview:_empty];
        if (NSClassFromString(@"UILongPressGestureRecognizer") != nil)
        {
            UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
            press.minimumPressDuration = 0.2;
            [self addGestureRecognizer:press];
        }
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(settingsChanged) name:TGOnegramSettingsDidChangeNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    if (_presentation == presentation)
        return;
    _presentation = presentation;
    [_barSurface removeFromSuperview];
    _barSurface = nil;
    if (presentation == nil)
        return;
    TGPresentationPallete *pallete = presentation.pallete;
    UIColor *fillColor = [pallete.textColor colorWithAlphaComponent:0.07f];
    if (!_outlined)
    {
        _barSurface = [[UIView alloc] init];
        _barSurface.backgroundColor = fillColor;
        _barSurface.layer.cornerRadius = [TGPresentation currentStyle] ? OGCurrentTabBarSystemBarThickness / 2 : 16;
    }
    else if ([TGPresentation currentStyle])
    {
        OGCurrentGlassView *glass = [[OGCurrentGlassView alloc] init];
        [TGCurrentStyle configureGlassView:glass dark:pallete.isDark];
        glass.cornerRadius = OGCurrentTabBarSystemBarThickness / 2;
        _barSurface = glass;
    }
    else
    {
        _barSurface = [[UIView alloc] init];
        _barSurface.backgroundColor = pallete.collectionMenuCellBackgroundColor;
        _barSurface.layer.cornerRadius = 16;
        _barSurface.layer.borderWidth = TGScreenPixel;
        _barSurface.layer.borderColor = pallete.collectionMenuSeparatorColor.CGColor;
    }
    _barSurface.userInteractionEnabled = false;
    [self insertSubview:_barSurface atIndex:0];
    _trayBorder.strokeColor = _outlined ? [pallete.secondaryTextColor colorWithAlphaComponent:0.45f].CGColor : NULL;
    _trayBorder.fillColor = _outlined ? [UIColor clearColor].CGColor : fillColor.CGColor;
    _caption.textColor = pallete.secondaryTextColor;
    _empty.textColor = pallete.secondaryTextColor;
    _stale = true;
    [self reload];
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (self.window != nil)
        [self reload];
}

- (void)settingsChanged
{
    [self reload];
}

+ (NSString *)titleOfKind:(NSInteger)kind
{
    switch (kind)
    {
        case TGMainTabsContactsLogicalIndex: return TGLocalized(@"Contacts.TabTitle");
        case TGMainTabsCallsLogicalIndex: return TGLocalized(@"Calls.TabTitle");
        case TGMainTabsChatsLogicalIndex: return TGLocalized(@"DialogList.TabTitle");
        case TGMainTabsSettingsLogicalIndex: return TGLocalized(@"Settings.TabTitle");
        case TGMainTabsProfileLogicalIndex: return TGLocalized(@"OnegramProfile.TabTitle");
        default: return TGLocalized(@"OnegramMusic.TabTitle");
    }
}

- (UIImage *)iconOfKind:(NSInteger)kind
{
    TGPresentationImages *images = _presentation.images;
    switch (kind)
    {
        case TGMainTabsContactsLogicalIndex: return images.tabBarContactsIcon;
        case TGMainTabsCallsLogicalIndex: return images.tabBarCallsIcon;
        case TGMainTabsChatsLogicalIndex: return images.tabBarChatsIcon;
        case TGMainTabsSettingsLogicalIndex: return images.tabBarSettingsIcon;
        case TGMainTabsProfileLogicalIndex: return images.tabBarProfileIcon;
        default: return images.tabBarMusicIcon;
    }
}

- (NSArray *)kindsOf:(NSArray *)tiles
{
    NSMutableArray *kinds = [NSMutableArray arrayWithCapacity:tiles.count];
    for (UIView *tile in tiles)
        [kinds addObject:@(tile.tag)];
    return kinds;
}

- (void)reload
{
    if (_moving != nil || _applying || _presentation == nil)
        return;
    bool modern = [TGAppDelegateInstance.rootController.mainTabsController modernTabsEnabled];
    bool contactsHidden = [TGOnegramSettings boolForKey:TGOnegramSettingInterfaceHideContactsTab];
    bool callsHidden = !TGAppDelegateInstance.showCallsTab;
    NSInteger music = [TGMainTabsController musicTabIndex];
    NSMutableArray *bar = [NSMutableArray array];
    for (NSNumber *slot in [TGMainTabsController tabDisplayOrderForModernLayout:modern])
    {
        NSInteger index = slot.integerValue;
        if ([TGMainTabsController isTabVisible:index modern:modern callsHidden:callsHidden contactsHidden:contactsHidden])
            [bar addObject:index == music ? @(TGTabBarEditorMusic) : slot];
    }
    NSMutableArray *tray = [NSMutableArray array];
    for (NSNumber *kind in TGTabBarEditorHiddenOrder())
    {
        if (![bar containsObject:kind] && (kind.integerValue != TGMainTabsProfileLogicalIndex || modern))
            [tray addObject:kind];
    }
    if (!_stale && modern == _modern && [[self kindsOf:_bar] isEqualToArray:bar] && [[self kindsOf:_tray] isEqualToArray:tray])
        return;
    _stale = false;
    _modern = modern;
    _profile = modern ? [TGDatabaseInstance() loadUser:TGTelegraphInstance.clientUserId] : nil;
    for (UIView *tile in _bar)
        [tile removeFromSuperview];
    for (UIView *tile in _tray)
        [tile removeFromSuperview];
    [_bar removeAllObjects];
    [_tray removeAllObjects];
    for (NSNumber *kind in bar)
        [_bar addObject:[self tileOfKind:kind.integerValue]];
    for (NSNumber *kind in tray)
        [_tray addObject:[self tileOfKind:kind.integerValue]];
    [self paintTiles];
    [self setNeedsLayout];
}

- (UIControl *)tileOfKind:(NSInteger)kind
{
    UIControl *tile = [[UIControl alloc] init];
    tile.tag = kind;
    tile.isAccessibilityElement = true;
    tile.accessibilityLabel = [TGTabBarEditorView titleOfKind:kind];
    tile.accessibilityHint = TGLocalized(@"OnegramTabBar.EditorInfo");
    if (NSClassFromString(@"UILongPressGestureRecognizer") == nil)
    {
        [tile addTarget:self action:@selector(beginTrackingTab:event:) forControlEvents:UIControlEventTouchDown];
        [tile addTarget:self action:@selector(trackTab:event:) forControlEvents:UIControlEventTouchDragInside | UIControlEventTouchDragOutside];
        [tile addTarget:self action:@selector(endTrackingTab:event:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
        [tile addTarget:self action:@selector(cancelTrackingTab) forControlEvents:UIControlEventTouchCancel];
    }
    UIView *image = nil;
    if (kind == TGMainTabsProfileLogicalIndex && _profile != nil)
    {
        TGLetteredAvatarView *avatar = [[TGLetteredAvatarView alloc] initWithFrame:CGRectMake(0, 0, 26, 26)];
        [avatar setSingleFontSize:11 doubleFontSize:11 useBoldFont:true];
        NSString *url = _profile.photoFullUrlSmall.length != 0 ? _profile.photoFullUrlSmall : _profile.photoUrlSmall;
        UIImage *placeholder = [_presentation.images avatarPlaceholderWithDiameter:26];
        if (url.length != 0)
            [avatar loadImage:url filter:@"circle:26x26" placeholder:placeholder];
        else
            [avatar loadUserPlaceholderWithSize:CGSizeMake(26, 26) uid:_profile.uid firstName:_profile.firstName lastName:_profile.lastName placeholder:placeholder];
        image = avatar;
    }
    else
    {
        UIImageView *icon = [[UIImageView alloc] init];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        image = icon;
    }
    image.userInteractionEnabled = false;
    [tile addSubview:image];
    UILabel *label = [[UILabel alloc] init];
    label.text = [TGTabBarEditorView titleOfKind:kind];
    label.backgroundColor = [UIColor clearColor];
    label.font = TGMediumSystemFontOfSize(10);
    label.adjustsFontSizeToFitWidth = true;
    label.textAlignment = NSTextAlignmentCenter;
    label.userInteractionEnabled = false;
    [tile addSubview:label];
    [self addSubview:tile];
    return tile;
}

- (UIColor *)barInk
{
    TGPresentationPallete *pallete = _presentation.pallete;
    if ([TGPresentation currentStyle])
        return pallete.isDark ? [UIColor whiteColor] : [UIColor blackColor];
    return pallete.collectionMenuTextColor;
}

- (void)paint:(UIControl *)tile hidden:(bool)hidden
{
    TGPresentationPallete *pallete = _presentation.pallete;
    UIColor *ink = !hidden ? [self barInk] : tile.tag == TGTabBarEditorMusic ? pallete.accentColor : pallete.secondaryTextColor;
    UIView *image = tile.subviews[0];
    if (![image isKindOfClass:[TGLetteredAvatarView class]])
        ((UIImageView *)image).image = TGTintedImage([self iconOfKind:tile.tag], ink);
    ((UILabel *)tile.subviews[1]).textColor = ink;
    tile.backgroundColor = hidden ? [ink colorWithAlphaComponent:0.1f] : [UIColor clearColor];
    tile.layer.borderWidth = 0;
}

- (void)paintTiles
{
    for (UIControl *tile in _bar)
        [self paint:tile hidden:false];
    for (UIControl *tile in _tray)
        [self paint:tile hidden:true];
}

- (void)highlight:(UIControl *)tile
{
    UIColor *accent = _presentation.pallete.accentColor;
    tile.backgroundColor = [accent colorWithAlphaComponent:0.18f];
    tile.layer.borderColor = accent.CGColor;
    tile.layer.borderWidth = 1.5f;
}

- (NSUInteger)capacity
{
    return _modern ? 5 : 4;
}

- (CGRect)barFrame
{
    CGSize size = self.bounds.size;
    CGFloat width = MIN(500.0f, MAX(0.0f, size.width - 24.0f));
    return CGRectMake(floor((size.width - width) / 2), size.height - TGTabBarEditorBottom - OGCurrentTabBarSystemBarThickness, width, OGCurrentTabBarSystemBarThickness);
}

- (CGRect)barTrack
{
    return CGRectInset([self barFrame], OGCurrentTabBarInnerInset, OGCurrentTabBarInnerInset);
}

- (CGRect)trayFrame
{
    CGRect bar = [self barFrame];
    return CGRectMake(bar.origin.x, CGRectGetMinY(bar) - TGTabBarEditorSpacing - TGTabBarEditorTrayHeight, bar.size.width, TGTabBarEditorTrayHeight);
}

- (void)arrange:(UIControl *)tile frame:(CGRect)frame
{
    tile.bounds = CGRectMake(0, 0, frame.size.width, frame.size.height);
    tile.center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
    tile.layer.cornerRadius = [TGPresentation currentStyle] ? MIN(frame.size.width, frame.size.height) / 2 : 12;
    UIView *icon = tile.subviews[0];
    UIView *label = tile.subviews[1];
    icon.frame = CGRectMake(floor((frame.size.width - 26) / 2), 7, 26, 26);
    label.frame = CGRectMake(2, 34, MAX(0, frame.size.width - 4), 15);
}

- (void)layoutTiles
{
    CGRect track = [self barTrack];
    if (track.size.width <= 0)
        return;
    NSUInteger count = _bar.count + (_barGap >= 0 ? 1 : 0);
    CGFloat width = count > 0 ? track.size.width / count : 0;
    NSUInteger index = 0;
    for (UIControl *tile in _bar)
    {
        if ((NSInteger)index == _barGap)
            index++;
        [self arrange:tile frame:CGRectMake(track.origin.x + index * width, track.origin.y, width, track.size.height)];
        index++;
    }
    CGRect tray = [self trayFrame];
    CGFloat side = track.size.width / [self capacity];
    NSUInteger trayCount = _tray.count + (_trayGap >= 0 ? 1 : 0);
    CGFloat left = floor(CGRectGetMidX(tray) - side * trayCount / 2);
    CGFloat top = CGRectGetMinY(tray) + floor((tray.size.height - track.size.height) / 2);
    index = 0;
    for (UIControl *tile in _tray)
    {
        if ((NSInteger)index == _trayGap)
            index++;
        [self arrange:tile frame:CGRectMake(left + index * side, top, side, track.size.height)];
        index++;
    }
    _empty.alpha = trayCount == 0 ? 1.0f : 0.0f;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _barSurface.frame = [self barFrame];
    CGRect tray = [self trayFrame];
    _caption.frame = CGRectMake(tray.origin.x + 6, CGRectGetMinY(tray) - TGTabBarEditorCaptionHeight, tray.size.width - 12, 16);
    _empty.frame = CGRectInset(tray, 16, 0);
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _trayBorder.frame = self.bounds;
    _trayBorder.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(tray, 0.5f, 0.5f) cornerRadius:[TGPresentation currentStyle] ? tray.size.height / 2 : 16].CGPath;
    [CATransaction commit];
    [self layoutTiles];
}

- (NSInteger)musicSlotFor:(NSArray *)kinds
{
    if (![kinds containsObject:@(TGMainTabsChatsLogicalIndex)] || ![kinds containsObject:@(TGMainTabsSettingsLogicalIndex)])
        return TGTabBarEditorInvalid;
    bool profile = [kinds containsObject:@(TGMainTabsProfileLogicalIndex)];
    if (profile && !_modern)
        return TGTabBarEditorInvalid;
    if (![kinds containsObject:@(TGTabBarEditorMusic)])
        return _modern && !profile ? TGTabBarEditorInvalid : -1;
    if (_modern && !profile)
        return TGMainTabsProfileLogicalIndex;
    NSMutableArray *free = [NSMutableArray array];
    if (![kinds containsObject:@(TGMainTabsContactsLogicalIndex)])
        [free addObject:@(TGMainTabsContactsLogicalIndex)];
    if (![kinds containsObject:@(TGMainTabsCallsLogicalIndex)])
        [free addObject:@(TGMainTabsCallsLogicalIndex)];
    if (free.count == 0)
        return TGTabBarEditorInvalid;
    NSNumber *current = @([TGMainTabsController musicTabIndex]);
    return [free containsObject:current] ? current.integerValue : [free[0] integerValue];
}

- (NSArray *)settleRemoval:(NSArray *)kinds at:(NSUInteger)index
{
    if ([self musicSlotFor:kinds] != TGTabBarEditorInvalid)
        return kinds;
    if (_modern && ![kinds containsObject:@(TGMainTabsProfileLogicalIndex)] && ![kinds containsObject:@(TGTabBarEditorMusic)])
    {
        NSMutableArray *restored = [kinds mutableCopy];
        [restored insertObject:@(TGMainTabsProfileLogicalIndex) atIndex:MIN(index, restored.count)];
        if ([self musicSlotFor:restored] != TGTabBarEditorInvalid)
            return restored;
    }
    return nil;
}

- (NSUInteger)trayIndexOfKind:(NSInteger)kind in:(NSArray *)tiles
{
    NSArray *order = TGTabBarEditorHiddenOrder();
    NSUInteger rank = [order indexOfObject:@(kind)];
    NSUInteger index = 0;
    for (UIView *tile in tiles)
    {
        if ([order indexOfObject:@(tile.tag)] < rank)
            index++;
    }
    return index;
}

- (NSUInteger)barIndexAt:(CGFloat)x count:(NSUInteger)count
{
    CGRect track = [self barTrack];
    if (count == 0 || track.size.width <= 0)
        return 0;
    NSInteger index = (NSInteger)floor((x - track.origin.x) * count / track.size.width);
    return (NSUInteger)MAX(0, MIN((NSInteger)count - 1, index));
}

- (UIControl *)tileAt:(CGPoint)point
{
    for (NSArray *tiles in @[_bar, _tray])
    {
        for (UIControl *tile in tiles)
        {
            if (CGRectContainsPoint(tile.frame, point))
                return tile;
        }
    }
    return nil;
}

- (void)drag:(UILongPressGestureRecognizer *)press
{
    [self moveAt:[press locationInView:self] state:press.state];
}

- (void)beginTrackingTab:(UIControl *)tile event:(UIEvent *)event
{
    [self moveAt:[[[event touchesForView:tile] anyObject] locationInView:self] state:UIGestureRecognizerStateBegan];
}

- (void)trackTab:(UIControl *)tile event:(UIEvent *)event
{
    [self moveAt:[[[event touchesForView:tile] anyObject] locationInView:self] state:UIGestureRecognizerStateChanged];
}

- (void)endTrackingTab:(UIControl *)tile event:(UIEvent *)event
{
    [self moveAt:[[[event touchesForView:tile] anyObject] locationInView:self] state:UIGestureRecognizerStateEnded];
}

- (void)cancelTrackingTab
{
    [self moveAt:CGPointZero state:UIGestureRecognizerStateCancelled];
}

- (void)moveAt:(CGPoint)point state:(UIGestureRecognizerState)state
{
    if (state == UIGestureRecognizerStateBegan)
    {
        [self liftAt:point];
        return;
    }
    if (_moving == nil)
        return;
    if (state == UIGestureRecognizerStateChanged || state == UIGestureRecognizerStateEnded)
    {
        CGSize size = self.bounds.size;
        _moving.center = CGPointMake(MAX(0, MIN(size.width, point.x + _grab.x)), MAX(0, MIN(size.height, point.y + _grab.y)));
        [self hover];
        if (state == UIGestureRecognizerStateEnded)
            [self drop];
    }
    else
        [self cancelDrag];
}

- (void)liftAt:(CGPoint)point
{
    UIControl *tile = [self tileAt:point];
    if (tile == nil || _moving != nil)
        return;
    _moving = tile;
    _startBar = [self kindsOf:_bar];
    NSUInteger index = [_bar indexOfObjectIdenticalTo:tile];
    _fromBar = index != NSNotFound;
    if (_fromBar)
    {
        [_bar removeObjectAtIndex:index];
        _barGap = (NSInteger)index;
    }
    else
    {
        index = [_tray indexOfObjectIdenticalTo:tile];
        [_tray removeObjectAtIndex:index];
        _trayGap = (NSInteger)index;
    }
    _origin = index;
    _grab = CGPointMake(tile.center.x - point.x, tile.center.y - point.y);
    [self bringSubviewToFront:tile];
    OGPlatformApplyRoundedViewShadow(tile, [UIColor blackColor], 0.25f, 8, CGSizeMake(0, 4), tile.layer.cornerRadius);
    TGTabBarEditorAnimate(0.18, ^
    {
        tile.transform = CGAffineTransformMakeScale(TGTabBarEditorLift, TGTabBarEditorLift);
        tile.backgroundColor = self->_presentation.pallete.collectionMenuCellBackgroundColor;
    });
}

- (void)hover
{
    CGPoint center = _moving.center;
    NSInteger kind = _moving.tag;
    NSInteger barGap = -1;
    NSInteger trayGap = -1;
    UIControl *target = nil;
    NSArray *kinds = [self kindsOf:_bar];
    if (center.y >= CGRectGetMinY([self barFrame]) - 12)
    {
        NSUInteger insertion = [self barIndexAt:center.x count:_bar.count + 1];
        NSMutableArray *inserted = [kinds mutableCopy];
        [inserted insertObject:@(kind) atIndex:insertion];
        if ([self musicSlotFor:inserted] != TGTabBarEditorInvalid)
            barGap = (NSInteger)insertion;
        else if (_bar.count != 0)
        {
            NSUInteger under = [self barIndexAt:center.x count:_bar.count];
            NSMutableArray *replaced = [kinds mutableCopy];
            replaced[under] = @(kind);
            if ([self musicSlotFor:replaced] != TGTabBarEditorInvalid)
                target = _bar[under];
        }
    }
    else if (!_fromBar || [self settleRemoval:kinds at:_origin] != nil)
        trayGap = (NSInteger)[self trayIndexOfKind:kind in:_tray];
    if (barGap < 0 && trayGap < 0 && target == nil)
    {
        if (_fromBar)
            barGap = (NSInteger)_origin;
        else
            trayGap = (NSInteger)_origin;
    }
    if (barGap == _barGap && trayGap == _trayGap && target == _target)
        return;
    if (_target != target)
    {
        if (_target != nil)
            [self paint:_target hidden:false];
        if (target != nil)
            [self highlight:target];
    }
    _barGap = barGap;
    _trayGap = trayGap;
    _target = target;
    TGTabBarEditorAnimate(0.2, ^
    {
        [self layoutTiles];
    });
}

- (void)drop
{
    UIControl *tile = _moving;
    NSMutableArray *bar = [_bar mutableCopy];
    NSMutableArray *tray = [_tray mutableCopy];
    if (_target != nil)
    {
        bar[[bar indexOfObjectIdenticalTo:_target]] = tile;
        [tray insertObject:_target atIndex:[self trayIndexOfKind:_target.tag in:tray]];
    }
    else if (_barGap >= 0)
        [bar insertObject:tile atIndex:(NSUInteger)_barGap];
    else
    {
        [tray insertObject:tile atIndex:[self trayIndexOfKind:tile.tag in:tray]];
        NSArray *settled = _fromBar ? [self settleRemoval:[self kindsOf:bar] at:_origin] : nil;
        if (settled.count > bar.count)
        {
            NSUInteger index = [[self kindsOf:tray] indexOfObject:@(TGMainTabsProfileLogicalIndex)];
            UIControl *profile = tray[index];
            [tray removeObjectAtIndex:index];
            [bar insertObject:profile atIndex:MIN(_origin, bar.count)];
        }
    }
    _moving = nil;
    _target = nil;
    _barGap = -1;
    _trayGap = -1;
    NSArray *kinds = [self kindsOf:bar];
    if ([self musicSlotFor:kinds] == TGTabBarEditorInvalid)
    {
        [self cancelLanding:tile];
        return;
    }
    _bar = bar;
    _tray = tray;
    [self land:tile];
    if (![kinds isEqualToArray:_startBar])
        [self apply:kinds];
}

- (void)cancelDrag
{
    UIControl *tile = _moving;
    if (tile == nil)
        return;
    _moving = nil;
    _target = nil;
    _barGap = -1;
    _trayGap = -1;
    [self cancelLanding:tile];
}

- (void)cancelLanding:(UIControl *)tile
{
    if (_fromBar && ![_bar containsObject:tile])
        [_bar insertObject:tile atIndex:MIN(_origin, _bar.count)];
    else if (!_fromBar && ![_tray containsObject:tile])
        [_tray insertObject:tile atIndex:MIN(_origin, _tray.count)];
    [self land:tile];
}

- (void)land:(UIControl *)tile
{
    OGPlatformApplyViewShadow(tile, nil, 0, 0, CGSizeZero);
    [self paintTiles];
    TGTabBarEditorAnimate(0.24, ^
    {
        tile.transform = CGAffineTransformIdentity;
        [self layoutTiles];
    });
}

- (void)apply:(NSArray *)kinds
{
    NSInteger music = [self musicSlotFor:kinds];
    if (music == TGTabBarEditorInvalid)
        return;
    NSArray *previous = [TGMainTabsController tabDisplayOrderForModernLayout:_modern];
    NSMutableArray *slots = [NSMutableArray arrayWithCapacity:kinds.count];
    for (NSNumber *kind in kinds)
        [slots addObject:kind.integerValue == TGTabBarEditorMusic ? @(music) : kind];
    NSMutableArray *order = [NSMutableArray arrayWithCapacity:previous.count];
    for (NSNumber *slot in previous)
        [order addObject:[slots containsObject:slot] ? [NSNull null] : slot];
    NSUInteger next = 0;
    for (NSUInteger i = 0; i < order.count && next < slots.count; i++)
    {
        if (order[i] == [NSNull null])
            order[i] = slots[next++];
    }
    NSArray *stored = [order isEqualToArray:[TGMainTabsController defaultTabOrderForModernLayout:_modern]] ? @[] : order;
    bool contacts = [kinds containsObject:@(TGMainTabsContactsLogicalIndex)];
    bool calls = [kinds containsObject:@(TGMainTabsCallsLogicalIndex)];
    _applying = true;
    if ([TGOnegramSettings integerForKey:TGOnegramSettingInterfaceMusicTab] != music)
        [TGOnegramSettings setInteger:music forKey:TGOnegramSettingInterfaceMusicTab];
    if ([TGOnegramSettings boolForKey:TGOnegramSettingInterfaceHideContactsTab] == contacts)
        [TGOnegramSettings setBool:!contacts forKey:TGOnegramSettingInterfaceHideContactsTab];
    if ((TGAppDelegateInstance.showCallsTab != 0) != calls)
        TGAppDelegateInstance.showCallsTab = calls;
    if (![[TGOnegramSettings arrayForKey:TGOnegramSettingInterfaceTabOrder] isEqualToArray:stored])
        [TGOnegramSettings setArray:stored forKey:TGOnegramSettingInterfaceTabOrder];
    _applying = false;
    [self reload];
}

@end

@interface TGTabBarEditorPanel ()
{
    TGPresentation *_presentation;
    UIControl *_dim;
    UIView *_card;
    UILabel *_title;
    UILabel *_text;
    TGTabBarEditorView *_editor;
    UIButton *_done;
    bool _shown;
}
@end

@implementation TGTabBarEditorPanel

+ (void)presentInView:(UIView *)view presentation:(TGPresentation *)presentation
{
    TGTabBarEditorPanel *panel = [[TGTabBarEditorPanel alloc] initWithFrame:view.bounds presentation:presentation];
    panel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [view addSubview:panel];
    [panel layoutIfNeeded];
    [panel show];
}

- (instancetype)initWithFrame:(CGRect)frame presentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _presentation = presentation;
        TGPresentationPallete *pallete = presentation.pallete;
        _dim = [[UIControl alloc] init];
        _dim.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.4f];
        _dim.alpha = 0.0f;
        [_dim addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_dim];
        _card = [[UIView alloc] init];
        _card.backgroundColor = pallete.backgroundColor;
        _card.layer.cornerRadius = 14;
        [self addSubview:_card];
        _title = [[UILabel alloc] init];
        _title.backgroundColor = [UIColor clearColor];
        _title.font = TGBoldSystemFontOfSize(18);
        _title.textColor = pallete.textColor;
        _title.textAlignment = NSTextAlignmentCenter;
        _title.text = TGLocalized(@"OnegramMusic.TabOfferTitle");
        [_card addSubview:_title];
        _text = [[UILabel alloc] init];
        _text.backgroundColor = [UIColor clearColor];
        _text.font = TGSystemFontOfSize(14);
        _text.textColor = pallete.secondaryTextColor;
        _text.textAlignment = NSTextAlignmentCenter;
        _text.numberOfLines = 0;
        _text.text = TGLocalized(@"OnegramMusic.TabOffer");
        [_card addSubview:_text];
        _editor = [[TGTabBarEditorView alloc] init];
        _editor.presentation = presentation;
        [_card addSubview:_editor];
        _done = [UIButton buttonWithType:UIButtonTypeCustom];
        _done.titleLabel.font = TGSemiboldSystemFontOfSize(17);
        [_done setTitle:TGLocalized(@"Common.Done") forState:UIControlStateNormal];
        [_done setTitleColor:pallete.accentColor forState:UIControlStateNormal];
        [_done setTitleColor:[pallete.accentColor colorWithAlphaComponent:0.4f] forState:UIControlStateHighlighted];
        [_done addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
        [_card addSubview:_done];
    }
    return self;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    _dim.frame = self.bounds;
    CGFloat bottom = [TGViewController safeAreaInsetForOrientation:[UIApplication sharedApplication].statusBarOrientation].bottom;
    CGFloat width = MIN(size.width, 500.0f);
    CGFloat inner = width - 40.0f;
    CGFloat titleHeight = ceil([_title sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
    CGFloat textHeight = ceil([_text sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
    CGFloat y = 22.0f;
    _title.frame = CGRectMake(20.0f, y, inner, titleHeight);
    y += titleHeight + 6.0f;
    _text.frame = CGRectMake(20.0f, y, inner, textHeight);
    y += textHeight + 10.0f;
    _editor.frame = CGRectMake(0.0f, y, width, [TGTabBarEditorView height]);
    y += [TGTabBarEditorView height] + 2.0f;
    _done.frame = CGRectMake(20.0f, y, inner, 44.0f);
    y += 44.0f + 8.0f + bottom;
    CGFloat radius = _card.layer.cornerRadius;
    _card.frame = CGRectMake(floor((size.width - width) / 2), _shown ? size.height - y : size.height + radius, width, y + radius);
    OGPlatformApplyRoundedViewShadow(_card, [UIColor blackColor], 0.2f, 12, CGSizeMake(0, -2), radius);
}

- (void)show
{
    _shown = true;
    [UIView animateWithDuration:0.32 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^
    {
        self->_dim.alpha = 1.0f;
        [self setNeedsLayout];
        [self layoutIfNeeded];
    } completion:nil];
}

- (void)dismiss
{
    if (!_shown)
        return;
    _shown = false;
    [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^
    {
        self->_dim.alpha = 0.0f;
        [self setNeedsLayout];
        [self layoutIfNeeded];
    } completion:^(__unused BOOL finished)
    {
        [self removeFromSuperview];
    }];
}

@end
