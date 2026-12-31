#import <UIKit/UIKit.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@class TGPresentation;
@class TGUser;

typedef enum {
    TGMainTabsContactsLogicalIndex = 0,
    TGMainTabsCallsLogicalIndex = 1,
    TGMainTabsChatsLogicalIndex = 2,
    TGMainTabsSettingsLogicalIndex = 3,
    TGMainTabsProfileLogicalIndex = 4
} TGMainTabsLogicalIndex;

@interface TGMainTabsController : UITabBarController <TGViewControllerNavigationBarAppearance, TGNavigationControllerTabsController>

@property (nonatomic, copy) void (^debugReady)(void);
@property (nonatomic, copy) void (^onControllerInsetUpdated)(CGFloat);

- (instancetype)initWithPresentation:(TGPresentation *)presentation;
- (void)setStartupViewController:(UIViewController *)viewController logicalIndex:(NSUInteger)logicalIndex prepareControllers:(NSArray *(^)(void))prepareControllers;
- (NSUInteger)logicalSelectedIndex;
- (void)setPresentation:(TGPresentation *)presentation;

- (void)setIgnoreKeyboardFrameChange:(bool)ignore restoringFocus:(bool)restoringFocus;

- (void)setUnreadArrow:(NSNumber *)up;
- (void)setUnreadCount:(int)unreadCount;
- (void)setMissedCallsCount:(int)callsCount;

- (void)setCallsHidden:(bool)hidden animated:(bool)animated;
- (void)setModernTabsEnabled:(bool)enabled animated:(bool)animated;
- (bool)modernTabsEnabled;
- (void)setProfileUser:(TGUser *)user;
- (void)setContactsHidden:(bool)hidden animated:(bool)animated;
- (void)reloadTabOrder;
- (void)reloadTabChats;
- (void)reloadMusicTab;
- (void)reloadTabBarStyle;
+ (NSInteger)musicTabIndex;
+ (bool)musicTabOffered;
+ (void)markMusicTabOffered;
+ (bool)isTabVisible:(NSInteger)index modern:(bool)modern callsHidden:(bool)callsHidden contactsHidden:(bool)contactsHidden;
+ (NSArray *)tabDisplayOrderForModernLayout:(bool)modernLayout;
+ (NSArray *)defaultTabOrderForModernLayout:(bool)modernLayout;
+ (CGFloat)tabBarHeightForLandscape:(bool)landscape;
+ (CGFloat)accessoryBottomInset;

- (void)localizationUpdated;

- (void)setSelectionToolbar:(UIView *)selectionToolbar animated:(bool)animated;

- (CGRect)frameForRightmostTab;
- (UIView *)viewForRightmostTab;

- (void)controllerInsetUpdated:(UIEdgeInsets)newInset;

@end
