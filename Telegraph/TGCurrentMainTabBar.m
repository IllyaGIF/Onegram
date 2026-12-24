#import "TGCurrentMainTabBar.h"

#import "../OnegramUI/Current/OGCurrentTabBar.h"
#import "../OnegramUI/Current/OGCurrentTabBarLayout.h"
#import "../OnegramPlatform/OGPlatformVersion.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"

#import "TGCommon.h"
#import "TGCurrentStyle.h"
#import "TGMainTabsController.h"
#import "TGOnegramSettings.h"
#import "TGPresentation.h"
#import "TGPresentationAssets.h"
#import "TGTabBarChats.h"

static const CGFloat TGCurrentMainTabBarAvatarSide = 26.0f;
static const CGFloat TGCurrentMainTabBarAvatarRingSide = 31.0f;
static const CGFloat TGCurrentMainTabBarSystemSideInset = 21.0f;
static const CGFloat TGCurrentMainTabBarSystemMinimumBottomInset = 21.0f;
static const CGFloat TGCurrentMainTabBarHomeButtonBottomInset = 8.0f;
static const CGFloat TGCurrentMainTabBarHomeIndicatorAllowance = 13.0f;
static const CGFloat TGCurrentMainTabBarKeyboardSpacing = 8.0f;
static const CGFloat TGCurrentMainTabBarWideMinimumWidth = 568.0f;
static const CGFloat TGCurrentMainTabBarRegularMaximumWidth = 500.0f;

typedef struct {
    bool compact;
    bool systemLayout;
    CGFloat barHeight;
    CGFloat bottomInset;
    CGFloat sideInset;
} TGCurrentMainTabBarPlacement;

static TGCurrentMainTabBarPlacement TGCurrentMainTabBarPlacementFor(CGSize containerSize, UIEdgeInsets safeAreaInset, CGFloat keyboardHeight)
{
    TGCurrentMainTabBarPlacement placement;
    placement.compact = TGIsPad();
    bool wide = containerSize.width > containerSize.height && containerSize.width >= TGCurrentMainTabBarWideMinimumWidth;
    placement.systemLayout = !placement.compact && !wide;
    if (placement.systemLayout)
        placement.barHeight = OGCurrentTabBarSystemBarThickness;
    else if (placement.compact)
        placement.barHeight = OGCurrentTabBarCompactBarThickness;
    else
        placement.barHeight = OGCurrentTabBarItemLength + OGCurrentTabBarInnerInset * 2.0f;

    CGFloat panelsBottomInset = OGCurrentTabBarFloatingBottomInset(safeAreaInset.bottom);
    CGFloat keyboardBottomInset = keyboardHeight > FLT_EPSILON ? keyboardHeight + TGCurrentMainTabBarKeyboardSpacing : 0.0f;
    if (placement.systemLayout)
    {
        CGFloat restingBottomInset = safeAreaInset.bottom > FLT_EPSILON ? MAX(TGCurrentMainTabBarSystemMinimumBottomInset, safeAreaInset.bottom - TGCurrentMainTabBarHomeIndicatorAllowance) : TGCurrentMainTabBarHomeButtonBottomInset;
        placement.bottomInset = MAX(restingBottomInset, keyboardBottomInset);
        placement.sideInset = TGCurrentMainTabBarSystemSideInset;
    }
    else
    {
        placement.bottomInset = MAX(panelsBottomInset, keyboardBottomInset);
        placement.sideInset = MAX(panelsBottomInset, keyboardBottomInset) <= 28.0f ? 20.0f : 12.0f;
    }
    return placement;
}

@interface TGCurrentMainTabBar () <OGCurrentTabBarDelegate>
{
    OGCurrentTabBar *_bar;
    TGPresentation *_presentation;
    NSArray *_items;
    NSArray *_displayOrder;
    NSArray *_visibleLogicalIndices;
    bool _callsHidden;
    bool _contactsHidden;
    bool _profileHidden;
    int _callsCount;
    int _messagesCount;
    NSNumber *_unreadArrowUp;
    TGUser *_profileUser;
    NSString *_profileAvatarUrl;
    TGLetteredAvatarView *_avatarView;
    UIView *_selectedAvatarContainer;
    TGLetteredAvatarView *_selectedAvatarView;
    CGSize _containerSize;
    UIEdgeInsets _safeAreaInset;
    CGFloat _keyboardHeight;
    NSInteger _musicIndex;
    NSArray *_chats;
    NSArray *_chatItems;
}

@end

@implementation TGCurrentMainTabBar

@synthesize tabDelegate = _tabDelegate;
@synthesize selectedIndex = _selectedIndex;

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

        NSMutableArray *items = [[NSMutableArray alloc] init];
        for (int index = TGMainTabsContactsLogicalIndex; index <= TGMainTabsProfileLogicalIndex; index++)
            [items addObject:[[OGCurrentTabBarItem alloc] init]];
        _items = items;

        _bar = [[OGCurrentTabBar alloc] init];
        _bar.delegate = self;
        _bar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_bar];

        [self updateTitles];
        [self applyPresentation];
        [self reloadChats];

        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onegramSettingsChanged:) name:TGOnegramSettingsDidChangeNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    _bar.delegate = nil;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

+ (CGFloat)contentInsetForContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    TGCurrentMainTabBarPlacement placement = TGCurrentMainTabBarPlacementFor(containerSize, safeAreaInset, 0.0f);
    return MAX(0.0f, placement.barHeight + placement.bottomInset - safeAreaInset.bottom);
}

- (void)onegramSettingsChanged:(NSNotification *)notification
{
    NSString *key = notification.userInfo[TGOnegramSettingsChangedKey];
    if (key == nil || [key isEqualToString:TGOnegramSettingCurrentGlass] || [key hasPrefix:@"Onegram.PowerSaving"])
        [self applyGlass];
}

- (void)applyGlass
{
    _bar.glassLevel = [TGCurrentStyle glassLevel];
    _bar.sharpBackdrop = [TGCurrentStyle sharpBackdrop];
}

- (OGCurrentTabBarItem *)itemForLogicalIndex:(int)logicalIndex
{
    return [_items objectAtIndex:(NSUInteger)logicalIndex];
}

- (void)updateTitles
{
    [self itemForLogicalIndex:TGMainTabsContactsLogicalIndex].title = TGStartupLocalized(@"Contacts.TabTitle");
    [self itemForLogicalIndex:TGMainTabsCallsLogicalIndex].title = TGStartupLocalized(@"Calls.TabTitle");
    [self itemForLogicalIndex:TGMainTabsChatsLogicalIndex].title = TGStartupLocalized(@"DialogList.TabTitle");
    [self itemForLogicalIndex:TGMainTabsSettingsLogicalIndex].title = TGStartupLocalized(@"Settings.TabTitle");
    [self itemForLogicalIndex:TGMainTabsProfileLogicalIndex].title = TGLocalized(@"OnegramProfile.TabTitle");
    if (_musicIndex >= 0)
        [self itemForLogicalIndex:(int)_musicIndex].title = TGLocalized(@"OnegramMusic.TabTitle");
}

- (UIColor *)unselectedColor
{
    return _presentation.pallete.isDark ? [UIColor whiteColor] : [UIColor blackColor];
}

- (UIColor *)selectedColor
{
    UIColor *accent = _presentation.pallete.accentColor;
    return accent != nil ? accent : [self unselectedColor];
}

- (void)applyPresentation
{
    bool dark = _presentation.pallete.isDark;
    UIColor *unselected = [self unselectedColor];
    UIColor *selected = [self selectedColor];

    _bar.dark = dark;
    [self applyGlass];
    _bar.titleColor = unselected;
    _bar.selectedTitleColor = selected;
    _bar.titleFont = TGMediumSystemFontOfSize(10.0f);
    _bar.selectedTitleFont = TGSemiboldSystemFontOfSize(10.0f);
    _bar.badgeFont = TGMediumSystemFontOfSize(12.0f);

    OGCurrentTabBarItem *contacts = [self itemForLogicalIndex:TGMainTabsContactsLogicalIndex];
    contacts.image = [TGPresentationAssets tabBarContactsIcon:unselected];
    contacts.selectedImage = [TGPresentationAssets tabBarContactsIcon:selected];
    OGCurrentTabBarItem *calls = [self itemForLogicalIndex:TGMainTabsCallsLogicalIndex];
    calls.image = [TGPresentationAssets tabBarCallsIcon:unselected];
    calls.selectedImage = [TGPresentationAssets tabBarCallsIcon:selected];
    OGCurrentTabBarItem *settings = [self itemForLogicalIndex:TGMainTabsSettingsLogicalIndex];
    settings.image = [TGPresentationAssets tabBarSettingsIcon:unselected];
    settings.selectedImage = [TGPresentationAssets tabBarSettingsIcon:selected];
    OGCurrentTabBarItem *profile = [self itemForLogicalIndex:TGMainTabsProfileLogicalIndex];
    profile.image = [TGPresentationAssets tabBarProfileIcon:unselected];
    profile.selectedImage = [TGPresentationAssets tabBarProfileIcon:selected];
    if (_musicIndex >= 0)
    {
        OGCurrentTabBarItem *music = [self itemForLogicalIndex:(int)_musicIndex];
        music.image = [TGPresentationAssets tabBarMusicIcon:unselected];
        music.selectedImage = [TGPresentationAssets tabBarMusicIcon:selected];
    }
    _selectedAvatarContainer.layer.borderColor = selected.CGColor;
    [self updateChatsImages];
}

- (void)updateChatsImages
{
    OGCurrentTabBarItem *chats = [self itemForLogicalIndex:TGMainTabsChatsLogicalIndex];
    chats.image = [TGPresentationAssets tabBarChatsIcon:[self unselectedColor] downArrow:nil];
    NSNumber *downArrow = nil;
    if (_selectedIndex == TGMainTabsChatsLogicalIndex && _unreadArrowUp != nil)
        downArrow = [NSNumber numberWithBool:!_unreadArrowUp.boolValue];
    chats.selectedImage = [TGPresentationAssets tabBarChatsIcon:[self selectedColor] downArrow:downArrow];
    [_bar reloadItems];
}

- (void)updateBadges
{
    [self itemForLogicalIndex:TGMainTabsCallsLogicalIndex].badge = _callsCount > 0 && _musicIndex != TGMainTabsCallsLogicalIndex ? TGMainTabsBadgeText(_callsCount) : nil;
    int messages = MAX(0, _messagesCount - _callsCount);
    [self itemForLogicalIndex:TGMainTabsChatsLogicalIndex].badge = messages > 0 ? TGMainTabsBadgeText(messages) : nil;
    [_bar reloadItems];
    [self setNeedsLayout];
}

- (void)reloadVisibleItems
{
    NSMutableArray *visible = [[NSMutableArray alloc] init];
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (NSNumber *logicalIndex in _displayOrder)
    {
        int index = [logicalIndex intValue];
        if (![TGMainTabsController isTabVisible:index modern:!_profileHidden callsHidden:_callsHidden contactsHidden:_contactsHidden])
            continue;
        [visible addObject:logicalIndex];
        [items addObject:[self itemForLogicalIndex:index]];
    }
    _visibleLogicalIndices = visible;
    [items addObjectsFromArray:_chatItems];
    _bar.items = items;
    [self updateSelectionAnimated:false];
    [self relayout];
}

- (void)reloadChats
{
    NSArray *chats = [TGTabBarChats chats];
    if (_chats != nil && [_chats isEqualToArray:chats])
        return;
    _chats = chats;
    [self rebuildChatItems];
}

- (void)rebuildChatItems
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (TGTabBarChat *chat in _chats)
    {
        OGCurrentTabBarItem *item = [[OGCurrentTabBarItem alloc] init];
        item.title = chat.title;
        item.iconView = [chat avatarViewWithSide:TGCurrentMainTabBarAvatarSide presentation:_presentation];
        item.selectedIconView = [chat avatarViewWithSide:TGCurrentMainTabBarAvatarSide presentation:_presentation];
        [items addObject:item];
    }
    _chatItems = items;
    [self reloadVisibleItems];
}

- (void)updateSelectionAnimated:(bool)animated
{
    NSUInteger position = [_visibleLogicalIndices indexOfObject:[NSNumber numberWithInt:_selectedIndex]];
    [_bar setSelectedIndex:position == NSNotFound ? -1 : (NSInteger)position animated:animated];
}

- (void)setSelectedIndex:(int)selectedIndex
{
    _selectedIndex = selectedIndex;
    [self updateSelectionAnimated:self.window != nil];
    [self updateChatsImages];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    [self applyPresentation];
    [self reloadAvatarImages];
    [self rebuildChatItems];
}

- (void)setCallsTabHidden:(bool)hidden animated:(bool)__unused animated
{
    if (_callsHidden == hidden)
        return;
    _callsHidden = hidden;
    [self reloadVisibleItems];
}

- (void)setContactsTabHidden:(bool)hidden animated:(bool)__unused animated
{
    if (_contactsHidden == hidden)
        return;
    _contactsHidden = hidden;
    [self reloadVisibleItems];
}

- (void)setModernLayout:(bool)modernLayout animated:(bool)__unused animated
{
    NSArray *displayOrder = [TGMainTabsController tabDisplayOrderForModernLayout:modernLayout];
    if ([_displayOrder isEqualToArray:displayOrder] && _profileHidden == !modernLayout)
        return;
    _displayOrder = displayOrder;
    _profileHidden = !modernLayout;
    [self reloadVisibleItems];
}

- (void)reloadDisplayOrder
{
    NSArray *displayOrder = [TGMainTabsController tabDisplayOrderForModernLayout:!_profileHidden];
    if ([_displayOrder isEqualToArray:displayOrder])
        return;
    _displayOrder = displayOrder;
    [self reloadVisibleItems];
}

- (void)setProfileUser:(TGUser *)user
{
    OGCurrentTabBarItem *profile = [self itemForLogicalIndex:TGMainTabsProfileLogicalIndex];
    if (user == nil || _musicIndex == TGMainTabsProfileLogicalIndex)
    {
        _profileUser = nil;
        _profileAvatarUrl = nil;
        _avatarView = nil;
        _selectedAvatarView = nil;
        _selectedAvatarContainer = nil;
        profile.iconView = nil;
        profile.selectedIconView = nil;
        [_bar reloadItems];
        return;
    }

    if (_avatarView == nil)
    {
        _avatarView = [self createAvatarView];
        _selectedAvatarContainer = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGCurrentMainTabBarAvatarRingSide, TGCurrentMainTabBarAvatarRingSide)];
        _selectedAvatarContainer.backgroundColor = [UIColor clearColor];
        _selectedAvatarContainer.layer.cornerRadius = TGCurrentMainTabBarAvatarRingSide / 2.0f;
        _selectedAvatarContainer.layer.borderWidth = 1.5f;
        _selectedAvatarContainer.layer.borderColor = [self selectedColor].CGColor;
        _selectedAvatarView = [self createAvatarView];
        _selectedAvatarView.center = CGPointMake(TGCurrentMainTabBarAvatarRingSide / 2.0f, TGCurrentMainTabBarAvatarRingSide / 2.0f);
        [_selectedAvatarContainer addSubview:_selectedAvatarView];
        profile.iconView = _avatarView;
        profile.selectedIconView = _selectedAvatarContainer;
    }

    NSString *avatarUrl = user.photoFullUrlSmall.length != 0 ? user.photoFullUrlSmall : user.photoUrlSmall;
    bool changed = _profileUser.uid != user.uid || !TGStringCompare(_profileAvatarUrl, avatarUrl) || !TGStringCompare(_profileUser.firstName, user.firstName) || !TGStringCompare(_profileUser.lastName, user.lastName);
    _profileUser = user;
    _profileAvatarUrl = avatarUrl;
    if (changed)
        [self reloadAvatarImages];
    [_bar reloadItems];
}

- (TGLetteredAvatarView *)createAvatarView
{
    TGLetteredAvatarView *avatarView = [[TGLetteredAvatarView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGCurrentMainTabBarAvatarSide, TGCurrentMainTabBarAvatarSide)];
    avatarView.userInteractionEnabled = false;
    [avatarView setSingleFontSize:11.0f doubleFontSize:11.0f useBoldFont:true];
    avatarView.fadeTransition = true;
    return avatarView;
}

- (void)reloadAvatarImages
{
    if (_profileUser == nil)
        return;
    UIImage *placeholder = [_presentation.images avatarPlaceholderWithDiameter:TGCurrentMainTabBarAvatarSide];
    for (TGLetteredAvatarView *avatarView in @[_avatarView, _selectedAvatarView])
    {
        if (_profileAvatarUrl.length != 0)
            [avatarView loadImage:_profileAvatarUrl filter:[[NSString alloc] initWithFormat:@"circle:%.0fx%.0f", TGCurrentMainTabBarAvatarSide, TGCurrentMainTabBarAvatarSide] placeholder:placeholder];
        else
            [avatarView loadUserPlaceholderWithSize:CGSizeMake(TGCurrentMainTabBarAvatarSide, TGCurrentMainTabBarAvatarSide) uid:_profileUser.uid firstName:_profileUser.firstName lastName:_profileUser.lastName placeholder:placeholder];
    }
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (self.window != nil && _profileAvatarUrl.length != 0 && [_avatarView currentImage] == nil)
        [self reloadAvatarImages];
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

- (void)layoutInContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset landscape:(bool)__unused landscape
{
    _containerSize = containerSize;
    _safeAreaInset = safeAreaInset;
    [self relayout];
}

- (void)layoutInContainerSize:(CGSize)containerSize keyboardHeight:(CGFloat)keyboardHeight
{
    _containerSize = containerSize;
    _keyboardHeight = keyboardHeight;
    [self relayout];
}

- (void)relayout
{
    if (_containerSize.width < 1.0f || _containerSize.height < 1.0f)
        return;
    TGCurrentMainTabBarPlacement placement = TGCurrentMainTabBarPlacementFor(_containerSize, _safeAreaInset, _keyboardHeight);
    _bar.compact = placement.compact;
    _bar.systemLayout = placement.systemLayout;
    CGFloat availableWidth = _containerSize.width - placement.sideInset * 2.0f;
    if (!placement.systemLayout)
        availableWidth = MIN(TGCurrentMainTabBarRegularMaximumWidth, availableWidth);
    CGSize barSize = [_bar sizeThatFits:CGSizeMake(availableWidth, placement.barHeight)];
    CGFloat x;
    if (placement.systemLayout)
    {
        CGFloat scale = OGPlatformScreenScale();
        x = (CGFloat)floor((_containerSize.width - barSize.width) * 0.5f * scale + 0.5f) / scale;
    }
    else
        x = (CGFloat)floor((_containerSize.width - barSize.width) * 0.5f);
    self.frame = CGRectMake(x, _containerSize.height - barSize.height - placement.bottomInset, barSize.width, barSize.height);
    _bar.frame = self.bounds;
    [_bar setNeedsLayout];
}

- (UIView *)viewForRightmostTab
{
    if (_visibleLogicalIndices.count == 0)
        return nil;
    return [_bar viewForItemAtIndex:_visibleLogicalIndices.count - 1];
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    UIView *result = [super hitTest:point withEvent:event];
    return result == self ? nil : result;
}

- (void)currentTabBar:(OGCurrentTabBar *)__unused tabBar didSelectItemAtIndex:(NSUInteger)index
{
    if (index >= _visibleLogicalIndices.count)
    {
        [self updateSelectionAnimated:true];
        NSUInteger chatIndex = index - _visibleLogicalIndices.count;
        if (chatIndex < _chats.count)
        {
            __strong id<TGTabBarDelegate> chatDelegate = _tabDelegate;
            [chatDelegate tabBarSelectedChat:((TGTabBarChat *)_chats[chatIndex]).peerId];
        }
        return;
    }
    int logicalIndex = [[_visibleLogicalIndices objectAtIndex:index] intValue];
    _selectedIndex = logicalIndex;
    [self updateChatsImages];
    __strong id<TGTabBarDelegate> delegate = _tabDelegate;
    [delegate tabBarSelectedItem:logicalIndex];
}

- (void)currentTabBar:(OGCurrentTabBar *)__unused tabBar didLongPressItemAtIndex:(NSUInteger)index
{
    if (index >= _visibleLogicalIndices.count)
        return;
    __strong id<TGTabBarDelegate> delegate = _tabDelegate;
    [delegate tabBarLongPressedItem:[[_visibleLogicalIndices objectAtIndex:index] intValue]];
}

@end
