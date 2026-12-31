#import "TGMaterialMainTabBar.h"

#import <QuartzCore/QuartzCore.h>

#import "../OnegramPlatform/OGPlatformMaterial.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"

#import "../OnegramUI/Current/OGCurrentEdgeEffectView.h"

#import "TGCommon.h"
#import "TGMainTabsController.h"
#import "TGMaterialDesign.h"
#import "TGPresentation.h"
#import "TGPresentationAssets.h"
#import "TGTabBarChats.h"

static const CGFloat TGMaterialTabBarHeight = 64.0f;
static const CGFloat TGMaterialTabIndicatorTop = 6.0f;
static const CGFloat TGMaterialTabIndicatorWidth = 56.0f;
static const CGFloat TGMaterialTabIndicatorHeight = 32.0f;
static const CGFloat TGMaterialTabIndicatorSideMargin = 4.0f;
static const CGFloat TGMaterialTabIndicatorOpacity = 0.125f;
static const CGFloat TGMaterialTabLabelTop = 42.0f;
static const CGFloat TGMaterialTabLabelHeight = 16.0f;
static const CGFloat TGMaterialTabLabelSideMargin = 2.0f;
static const CGFloat TGMaterialTabAvatarSide = 24.0f;
static const CGFloat TGMaterialTabBadgeHeight = 16.0f;
static const CGFloat TGMaterialTabBadgePadding = 8.0f;
static const CGFloat TGMaterialTabBadgeOffset = 4.0f;
static const CGFloat TGMaterialTabBadgeTop = 4.0f;
static const CGFloat TGMaterialTabSpringDamping = 0.8f;
static const CGFloat TGMaterialTabSpringStiffness = 380.0f;
static const NSTimeInterval TGMaterialTabColorDuration = 0.15;
static const NSTimeInterval TGMaterialTabLongPressDuration = 0.25;
static const CGFloat TGMaterialFloatingBarCompactHeight = 48.0f;
static const CGFloat TGMaterialFloatingBarMargin = 8.0f;
static const CGFloat TGMaterialFloatingBarSideMargin = 12.0f;
static const CGFloat TGMaterialFloatingBarContentInset = 6.0f;
static const CGFloat TGMaterialFloatingBarMaximumWidth = 480.0f;
static const CGFloat TGMaterialFloatingBarCompactScreenHeight = 568.0f;
static const CGFloat TGMaterialFloatingBarFadeExtension = 20.0f;

static bool TGMaterialTabBarFloats(void)
{
    return [TGPresentation materialStyle];
}

static bool TGMaterialTabBarCompact(void)
{
    CGSize screenSize = TGScreenSize();
    return TGMaterialTabBarFloats() && MAX(screenSize.width, screenSize.height) <= TGMaterialFloatingBarCompactScreenHeight;
}

static CGFloat TGMaterialTabBarContentHeight(void)
{
    return TGMaterialTabBarCompact() ? TGMaterialFloatingBarCompactHeight : TGMaterialTabBarHeight;
}

@interface TGMaterialTabView : UIControl
{
    UIView *_indicatorView;
    UIImageView *_iconView;
    UILabel *_titleLabel;
    UILabel *_badgeLabel;
    UIView *_customIconView;
    UIImage *_image;
    UIImage *_selectedImage;
    UIColor *_color;
    UIColor *_selectedColor;
}

- (void)setTitle:(NSString *)title;
- (void)setImage:(UIImage *)image selectedImage:(UIImage *)selectedImage;
- (void)setCustomIconView:(UIView *)customIconView;
- (void)setBadge:(NSString *)badge;
- (void)setColor:(UIColor *)color selectedColor:(UIColor *)selectedColor badgeColor:(UIColor *)badgeColor badgeTextColor:(UIColor *)badgeTextColor;
- (void)setChosen:(bool)chosen animated:(bool)animated;
- (void)setIndicatorColor:(UIColor *)indicatorColor;

@property (nonatomic) bool compact;

@end

@implementation TGMaterialTabView
{
    bool _chosen;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.isAccessibilityElement = true;
        self.accessibilityTraits = UIAccessibilityTraitButton;

        _indicatorView = [[UIView alloc] init];
        _indicatorView.userInteractionEnabled = false;
        _indicatorView.layer.cornerRadius = TGMaterialTabIndicatorHeight / 2.0f;
        _indicatorView.hidden = true;
        [self addSubview:_indicatorView];

        _iconView = [[UIImageView alloc] init];
        _iconView.contentMode = UIViewContentModeCenter;
        [self addSubview:_iconView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGMediumSystemFontOfSize(12.0f);
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.adjustsFontSizeToFitWidth = true;
        [self addSubview:_titleLabel];

        _badgeLabel = [[UILabel alloc] init];
        _badgeLabel.font = TGMediumSystemFontOfSize(11.0f);
        _badgeLabel.textAlignment = NSTextAlignmentCenter;
        _badgeLabel.layer.cornerRadius = TGMaterialTabBadgeHeight / 2.0f;
        _badgeLabel.clipsToBounds = true;
        _badgeLabel.hidden = true;
        [self addSubview:_badgeLabel];
    }
    return self;
}

- (void)setTitle:(NSString *)title
{
    _titleLabel.text = title;
    self.accessibilityLabel = title;
}

- (void)setImage:(UIImage *)image selectedImage:(UIImage *)selectedImage
{
    _image = image;
    _selectedImage = selectedImage;
    _iconView.image = _chosen ? _selectedImage : _image;
}

- (void)setCustomIconView:(UIView *)customIconView
{
    if (_customIconView == customIconView)
        return;
    [_customIconView removeFromSuperview];
    _customIconView = customIconView;
    _iconView.hidden = customIconView != nil;
    if (customIconView != nil)
        [self insertSubview:customIconView belowSubview:_badgeLabel];
    [self setNeedsLayout];
}

- (void)setBadge:(NSString *)badge
{
    _badgeLabel.text = badge;
    _badgeLabel.hidden = badge.length == 0;
    self.accessibilityValue = badge;
    [self setNeedsLayout];
}

- (void)setColor:(UIColor *)color selectedColor:(UIColor *)selectedColor badgeColor:(UIColor *)badgeColor badgeTextColor:(UIColor *)badgeTextColor
{
    _color = color;
    _selectedColor = selectedColor;
    _indicatorView.backgroundColor = [selectedColor colorWithAlphaComponent:TGMaterialTabIndicatorOpacity];
    _badgeLabel.backgroundColor = badgeColor;
    _badgeLabel.textColor = badgeTextColor;
    _titleLabel.textColor = _chosen ? _selectedColor : _color;
}

- (void)setIndicatorColor:(UIColor *)indicatorColor
{
    _indicatorView.backgroundColor = indicatorColor;
}

- (void)setCompact:(bool)compact
{
    _compact = compact;
    _titleLabel.hidden = compact;
    [self setNeedsLayout];
}

- (void)setChosen:(bool)chosen animated:(bool)animated
{
    if (_chosen == chosen)
        return;
    _chosen = chosen;
    self.accessibilityTraits = chosen ? UIAccessibilityTraitButton | UIAccessibilityTraitSelected : UIAccessibilityTraitButton;
    if (animated)
    {
        CATransition *transition = [CATransition animation];
        transition.type = kCATransitionFade;
        transition.duration = TGMaterialTabColorDuration;
        [_iconView.layer addAnimation:transition forKey:@"color"];
        [_titleLabel.layer addAnimation:transition forKey:@"color"];
    }
    _iconView.image = chosen ? _selectedImage : _image;
    _titleLabel.textColor = chosen ? _selectedColor : _color;
    _indicatorView.hidden = !chosen;
    if (chosen && animated)
        OGPlatformAnimateLayerWithSpring(_indicatorView.layer, @"transform.scale.x", 0.0f, 1.0f, TGMaterialTabSpringDamping, TGMaterialTabSpringStiffness);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    CGFloat centerX = CGFloor(width / 2.0f);
    CGFloat indicatorTop = _compact ? CGFloor((self.bounds.size.height - TGMaterialTabIndicatorHeight) / 2.0f) : TGMaterialTabIndicatorTop;
    CGFloat iconCenterY = indicatorTop + TGMaterialTabIndicatorHeight / 2.0f;
    CGFloat indicatorWidth = MIN(TGMaterialTabIndicatorWidth, MAX(0.0f, width - TGMaterialTabIndicatorSideMargin * 2.0f));

    _indicatorView.bounds = CGRectMake(0.0f, 0.0f, indicatorWidth, TGMaterialTabIndicatorHeight);
    _indicatorView.center = CGPointMake(centerX, iconCenterY);
    _iconView.frame = CGRectMake(centerX - TGMaterialTabIndicatorWidth / 2.0f, indicatorTop, TGMaterialTabIndicatorWidth, TGMaterialTabIndicatorHeight);
    _customIconView.center = CGPointMake(centerX, iconCenterY);
    _titleLabel.frame = CGRectMake(TGMaterialTabLabelSideMargin, TGMaterialTabLabelTop, MAX(0.0f, width - TGMaterialTabLabelSideMargin * 2.0f), TGMaterialTabLabelHeight);

    if (!_badgeLabel.hidden)
    {
        CGFloat badgeWidth = MAX(TGMaterialTabBadgeHeight, CGCeil([_badgeLabel sizeThatFits:CGSizeZero].width) + TGMaterialTabBadgePadding);
        _badgeLabel.frame = CGRectMake(centerX + TGMaterialTabBadgeOffset, indicatorTop + TGMaterialTabBadgeTop - TGMaterialTabIndicatorTop, badgeWidth, TGMaterialTabBadgeHeight);
    }
}

@end

@interface TGMaterialMainTabBar () <UIGestureRecognizerDelegate>
{
    TGPresentation *_presentation;
    UIView *_separatorView;
    UIView *_floatingView;
    OGCurrentEdgeEffectView *_fadeView;
    NSArray *_tabViews;
    NSArray *_displayOrder;
    NSArray *_chats;
    NSArray *_chatViews;
    TGLetteredAvatarView *_avatarView;
    TGUser *_profileUser;
    NSString *_profileAvatarUrl;
    NSNumber *_unreadArrowUp;
    NSInteger _musicIndex;
    UIEdgeInsets _safeAreaInset;
    bool _callsHidden;
    bool _contactsHidden;
    bool _profileHidden;
    int _callsCount;
    int _messagesCount;
}

@end

@implementation TGMaterialMainTabBar

@synthesize tabDelegate = _tabDelegate;
@synthesize selectedIndex = _selectedIndex;

+ (CGFloat)barHeight
{
    return TGMaterialTabBarContentHeight() + (TGMaterialTabBarFloats() ? TGMaterialFloatingBarMargin * 2.0f : 0.0f);
}

- (instancetype)initWithPresentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _presentation = presentation;
        _selectedIndex = TGMainTabsChatsLogicalIndex;
        _profileHidden = true;
        _displayOrder = [TGMainTabsController tabDisplayOrderForModernLayout:false];
        _musicIndex = [TGMainTabsController musicTabIndex];
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;

        _separatorView = [[UIView alloc] init];
        [self addSubview:_separatorView];

        if (TGMaterialTabBarFloats())
        {
            _separatorView.hidden = true;
            _fadeView = [[OGCurrentEdgeEffectView alloc] init];
            _fadeView.edge = OGCurrentEdgeBottom;
            _fadeView.contentAlpha = 1.0f;
            [self addSubview:_fadeView];
            _floatingView = [[UIView alloc] init];
            _floatingView.userInteractionEnabled = false;
            _floatingView.layer.cornerRadius = TGMaterialTabBarContentHeight() / 2.0f;
            [self addSubview:_floatingView];
        }

        NSMutableArray *tabViews = [[NSMutableArray alloc] init];
        for (int index = TGMainTabsContactsLogicalIndex; index <= TGMainTabsProfileLogicalIndex; index++)
        {
            TGMaterialTabView *tabView = [[TGMaterialTabView alloc] init];
            tabView.tag = index;
            tabView.compact = TGMaterialTabBarCompact();
            [tabView addTarget:self action:@selector(tabPressed:) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:tabView];
            [tabViews addObject:tabView];
        }
        _tabViews = tabViews;

        UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(chatsLongPressed:)];
        longPress.minimumPressDuration = TGMaterialTabLongPressDuration;
        longPress.delegate = self;
        [[self tabViewForLogicalIndex:TGMainTabsChatsLogicalIndex] addGestureRecognizer:longPress];

        [self updateTitles];
        [self applyPresentation];
        [[self tabViewForLogicalIndex:_selectedIndex] setChosen:true animated:false];
        [self reloadChats];
    }
    return self;
}

- (TGMaterialTabView *)tabViewForLogicalIndex:(NSInteger)logicalIndex
{
    return logicalIndex >= 0 && logicalIndex < (NSInteger)_tabViews.count ? _tabViews[(NSUInteger)logicalIndex] : nil;
}

- (UIColor *)normalColor
{
    return _presentation.pallete.tabTextColor;
}

- (UIColor *)selectedColor
{
    if (TGMaterialTabBarFloats())
        return _presentation.pallete.accentContainerTextColor;
    return _presentation.pallete.tabActiveIconColor;
}

- (void)updateTitles
{
    [[self tabViewForLogicalIndex:TGMainTabsContactsLogicalIndex] setTitle:TGLocalized(@"Contacts.TabTitle")];
    [[self tabViewForLogicalIndex:TGMainTabsCallsLogicalIndex] setTitle:TGLocalized(@"Calls.TabTitle")];
    [[self tabViewForLogicalIndex:TGMainTabsChatsLogicalIndex] setTitle:TGLocalized(@"DialogList.TabTitle")];
    [[self tabViewForLogicalIndex:TGMainTabsSettingsLogicalIndex] setTitle:TGLocalized(@"Settings.TabTitle")];
    [[self tabViewForLogicalIndex:TGMainTabsProfileLogicalIndex] setTitle:TGLocalized(@"OnegramProfile.TabTitle")];
    [[self tabViewForLogicalIndex:_musicIndex] setTitle:TGLocalized(@"OnegramMusic.TabTitle")];
}

- (void)applyColorsToTabView:(TGMaterialTabView *)tabView
{
    TGPresentationPallete *pallete = _presentation.pallete;
    [tabView setColor:[self normalColor] selectedColor:[self selectedColor] badgeColor:pallete.tabBadgeColor badgeTextColor:pallete.tabBadgeTextColor ?: [UIColor whiteColor]];
    if (TGMaterialTabBarFloats())
        [tabView setIndicatorColor:pallete.accentContainerColor];
}

- (void)applyPresentation
{
    TGPresentationPallete *pallete = _presentation.pallete;
    UIColor *normal = [self normalColor];
    UIColor *selected = [self selectedColor];
    self.backgroundColor = TGMaterialTabBarFloats() ? [UIColor clearColor] : pallete.barBackgroundColor;
    _floatingView.backgroundColor = [TGMaterialDesign floatingSurfaceColorForPallete:pallete];
    _fadeView.color = [TGMaterialDesign pageColorForPallete:pallete];
    _separatorView.backgroundColor = pallete.barSeparatorColor;
    for (TGMaterialTabView *tabView in _tabViews)
        [self applyColorsToTabView:tabView];

    [[self tabViewForLogicalIndex:TGMainTabsContactsLogicalIndex] setImage:[TGPresentationAssets tabBarContactsIcon:normal] selectedImage:[TGPresentationAssets tabBarContactsIcon:selected]];
    [[self tabViewForLogicalIndex:TGMainTabsCallsLogicalIndex] setImage:[TGPresentationAssets tabBarCallsIcon:normal] selectedImage:[TGPresentationAssets tabBarCallsIcon:selected]];
    [[self tabViewForLogicalIndex:TGMainTabsSettingsLogicalIndex] setImage:[TGPresentationAssets tabBarSettingsIcon:normal] selectedImage:[TGPresentationAssets tabBarSettingsIcon:selected]];
    [[self tabViewForLogicalIndex:TGMainTabsProfileLogicalIndex] setImage:[TGPresentationAssets tabBarProfileIcon:normal] selectedImage:[TGPresentationAssets tabBarProfileIcon:selected]];
    [[self tabViewForLogicalIndex:_musicIndex] setImage:[TGPresentationAssets tabBarMusicIcon:normal] selectedImage:[TGPresentationAssets tabBarMusicIcon:selected]];
    [self updateChatsImages];
}

- (void)updateChatsImages
{
    NSNumber *downArrow = nil;
    if (_selectedIndex == TGMainTabsChatsLogicalIndex && _unreadArrowUp != nil)
        downArrow = [NSNumber numberWithBool:!_unreadArrowUp.boolValue];
    [[self tabViewForLogicalIndex:TGMainTabsChatsLogicalIndex] setImage:[TGPresentationAssets tabBarChatsIcon:[self normalColor] downArrow:nil] selectedImage:[TGPresentationAssets tabBarChatsIcon:[self selectedColor] downArrow:downArrow]];
}

- (void)updateBadges
{
    NSString *callsBadge = _callsCount > 0 && _musicIndex != TGMainTabsCallsLogicalIndex ? TGMainTabsBadgeText(_callsCount) : nil;
    int messages = MAX(0, _messagesCount - _callsCount);
    [[self tabViewForLogicalIndex:TGMainTabsCallsLogicalIndex] setBadge:callsBadge];
    [[self tabViewForLogicalIndex:TGMainTabsChatsLogicalIndex] setBadge:messages > 0 ? TGMainTabsBadgeText(messages) : nil];
}

- (NSArray *)visibleTabViews
{
    NSMutableArray *views = [[NSMutableArray alloc] init];
    for (NSNumber *logicalIndex in _displayOrder)
    {
        TGMaterialTabView *tabView = [self tabViewForLogicalIndex:logicalIndex.integerValue];
        if (tabView != nil && [TGMainTabsController isTabVisible:logicalIndex.integerValue modern:!_profileHidden callsHidden:_callsHidden contactsHidden:_contactsHidden])
            [views addObject:tabView];
    }
    return views;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    [self applyPresentation];
    [self loadAvatar];
    [self rebuildChatViews];
}

- (void)setSelectedIndex:(int)selectedIndex
{
    bool animated = _selectedIndex != selectedIndex && self.window != nil;
    _selectedIndex = selectedIndex;
    for (TGMaterialTabView *tabView in _tabViews)
        [tabView setChosen:tabView.tag == selectedIndex animated:animated];
    [self updateChatsImages];
}

- (void)setCallsTabHidden:(bool)hidden animated:(bool)animated
{
    if (_callsHidden == hidden)
        return;
    _callsHidden = hidden;
    [self relayoutTabsAnimated:animated];
}

- (void)setContactsTabHidden:(bool)hidden animated:(bool)animated
{
    if (_contactsHidden == hidden)
        return;
    _contactsHidden = hidden;
    [self relayoutTabsAnimated:animated];
}

- (void)setModernLayout:(bool)modernLayout animated:(bool)animated
{
    NSArray *displayOrder = [TGMainTabsController tabDisplayOrderForModernLayout:modernLayout];
    if ([_displayOrder isEqualToArray:displayOrder] && _profileHidden == !modernLayout)
        return;
    _displayOrder = displayOrder;
    _profileHidden = !modernLayout;
    [self relayoutTabsAnimated:animated];
}

- (void)reloadDisplayOrder
{
    NSArray *displayOrder = [TGMainTabsController tabDisplayOrderForModernLayout:!_profileHidden];
    if ([_displayOrder isEqualToArray:displayOrder])
        return;
    _displayOrder = displayOrder;
    [self setNeedsLayout];
}

- (void)relayoutTabsAnimated:(bool)animated
{
    [self setNeedsLayout];
    if (!animated)
        return;
    [UIView animateWithDuration:0.3 animations:^
    {
        [self layoutIfNeeded];
    }];
}

- (void)reloadChats
{
    NSArray *chats = [TGTabBarChats chats];
    if (_chats != nil && [_chats isEqualToArray:chats])
        return;
    _chats = chats;
    [self rebuildChatViews];
}

- (void)rebuildChatViews
{
    for (UIView *view in _chatViews)
        [view removeFromSuperview];
    NSMutableArray *views = [[NSMutableArray alloc] init];
    for (TGTabBarChat *chat in _chats)
    {
        TGMaterialTabView *chatView = [[TGMaterialTabView alloc] init];
        [chatView setTitle:chat.title];
        chatView.compact = TGMaterialTabBarCompact();
        [chatView setCustomIconView:[chat avatarViewWithSide:TGMaterialTabAvatarSide presentation:_presentation]];
        [self applyColorsToTabView:chatView];
        [chatView addTarget:self action:@selector(chatPressed:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:chatView];
        [views addObject:chatView];
    }
    _chatViews = views;
    [self setNeedsLayout];
}

- (void)setProfileUser:(TGUser *)user
{
    TGMaterialTabView *profileView = [self tabViewForLogicalIndex:TGMainTabsProfileLogicalIndex];
    if (user == nil || _musicIndex == TGMainTabsProfileLogicalIndex)
    {
        _profileUser = nil;
        _profileAvatarUrl = nil;
        _avatarView = nil;
        [profileView setCustomIconView:nil];
        return;
    }
    if (_avatarView == nil)
    {
        _avatarView = [[TGLetteredAvatarView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGMaterialTabAvatarSide, TGMaterialTabAvatarSide)];
        _avatarView.userInteractionEnabled = false;
        [_avatarView setSingleFontSize:11.0f doubleFontSize:11.0f useBoldFont:true];
        _avatarView.fadeTransition = true;
        [profileView setCustomIconView:_avatarView];
    }
    NSString *avatarUrl = user.photoFullUrlSmall.length != 0 ? user.photoFullUrlSmall : user.photoUrlSmall;
    bool changed = _profileUser.uid != user.uid || !TGStringCompare(_profileAvatarUrl, avatarUrl) || !TGStringCompare(_profileUser.firstName, user.firstName) || !TGStringCompare(_profileUser.lastName, user.lastName);
    _profileUser = user;
    _profileAvatarUrl = avatarUrl;
    if (changed)
        [self loadAvatar];
}

- (void)loadAvatar
{
    if (_profileUser == nil)
        return;
    CGSize size = CGSizeMake(TGMaterialTabAvatarSide, TGMaterialTabAvatarSide);
    UIImage *placeholder = [_presentation.images avatarPlaceholderWithDiameter:TGMaterialTabAvatarSide];
    if (_profileAvatarUrl.length != 0)
        [_avatarView loadImage:_profileAvatarUrl filter:[[NSString alloc] initWithFormat:@"circle:%.0fx%.0f", size.width, size.height] placeholder:placeholder];
    else
        [_avatarView loadUserPlaceholderWithSize:size uid:_profileUser.uid firstName:_profileUser.firstName lastName:_profileUser.lastName placeholder:placeholder];
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (self.window != nil && _profileAvatarUrl.length != 0 && [_avatarView currentImage] == nil)
        [self loadAvatar];
}

- (void)setMissedCallsCount:(int)callsCount
{
    _callsCount = callsCount;
    [self updateBadges];
}

- (void)setUnreadCount:(int)unreadCount
{
    _messagesCount = unreadCount;
    [self updateBadges];
}

- (void)setUnreadArrowUp:(NSNumber *)arrowUp
{
    _unreadArrowUp = arrowUp;
    [self updateChatsImages];
}

- (void)tabPressed:(TGMaterialTabView *)tabView
{
    int index = (int)tabView.tag;
    [self setSelectedIndex:index];
    __strong id<TGTabBarDelegate> delegate = _tabDelegate;
    [delegate tabBarSelectedItem:index];
}

- (void)chatPressed:(TGMaterialTabView *)chatView
{
    NSUInteger index = [_chatViews indexOfObjectIdenticalTo:chatView];
    if (index == NSNotFound || index >= _chats.count)
        return;
    __strong id<TGTabBarDelegate> delegate = _tabDelegate;
    [delegate tabBarSelectedChat:((TGTabBarChat *)_chats[index]).peerId];
}

- (void)chatsLongPressed:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateBegan)
        return;
    __strong id<TGTabBarDelegate> delegate = _tabDelegate;
    [delegate tabBarLongPressedItem:TGMainTabsChatsLogicalIndex];
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)__unused gestureRecognizer
{
    return _selectedIndex == TGMainTabsChatsLogicalIndex;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat separatorHeight = TGScreenPixel;
    _separatorView.frame = CGRectMake(0.0f, 0.0f, self.bounds.size.width, separatorHeight);

    NSArray *visibleTabViews = [self visibleTabViews];
    for (TGMaterialTabView *tabView in _tabViews)
        tabView.hidden = ![visibleTabViews containsObject:tabView];
    NSArray *views = [visibleTabViews arrayByAddingObjectsFromArray:_chatViews];
    if (views.count == 0)
        return;
    CGRect contentFrame = CGRectMake(_safeAreaInset.left, 0.0f, self.bounds.size.width - _safeAreaInset.left - _safeAreaInset.right, TGMaterialTabBarContentHeight());
    if (_floatingView != nil)
    {
        CGFloat width = MIN(TGMaterialFloatingBarMaximumWidth, contentFrame.size.width - TGMaterialFloatingBarSideMargin * 2.0f);
        CGRect floatingFrame = CGRectMake(contentFrame.origin.x + CGFloor((contentFrame.size.width - width) / 2.0f), TGMaterialFloatingBarMargin, width, contentFrame.size.height);
        _floatingView.frame = floatingFrame;
        _fadeView.frame = CGRectMake(0.0f, -TGMaterialFloatingBarFadeExtension, self.bounds.size.width, self.bounds.size.height + TGMaterialFloatingBarFadeExtension);
        _fadeView.edgeSize = TGMaterialFloatingBarFadeExtension + TGMaterialFloatingBarMargin + floatingFrame.size.height;
        contentFrame = CGRectInset(floatingFrame, TGMaterialFloatingBarContentInset, 0.0f);
    }
    CGFloat itemWidth = contentFrame.size.width / views.count;
    [views enumerateObjectsUsingBlock:^(TGMaterialTabView *view, NSUInteger index, __unused BOOL *stop)
    {
        CGFloat minX = CGFloor(contentFrame.origin.x + itemWidth * index);
        CGFloat maxX = CGFloor(contentFrame.origin.x + itemWidth * (index + 1));
        view.frame = CGRectMake(minX, contentFrame.origin.y, maxX - minX, contentFrame.size.height);
    }];
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event
{
    if (_floatingView != nil)
        return CGRectContainsPoint(_floatingView.frame, point);
    return [super pointInside:point withEvent:event];
}

- (void)layoutInContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset landscape:(bool)__unused landscape
{
    _safeAreaInset = safeAreaInset;
    CGFloat height = [TGMaterialMainTabBar barHeight] + safeAreaInset.bottom;
    self.frame = CGRectMake(0.0f, containerSize.height - height, containerSize.width, height);
    [self setNeedsLayout];
}

- (void)layoutInContainerSize:(CGSize)containerSize keyboardHeight:(CGFloat)keyboardHeight
{
    CGFloat bottomInset = keyboardHeight > FLT_EPSILON ? keyboardHeight : _safeAreaInset.bottom;
    CGFloat barHeight = [TGMaterialMainTabBar barHeight];
    CGFloat height = keyboardHeight > FLT_EPSILON ? barHeight : barHeight + bottomInset;
    CGFloat originY = containerSize.height - barHeight - bottomInset;
    self.frame = CGRectMake(0.0f, originY, containerSize.width, height);
    [self setNeedsLayout];
}

- (UIView *)viewForRightmostTab
{
    return [self visibleTabViews].lastObject;
}

@end
