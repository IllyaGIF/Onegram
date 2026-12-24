#import <UIKit/UIKit.h>

@class TGPresentation;
@class TGUser;

@protocol TGTabBarDelegate <NSObject>

- (void)tabBarSelectedItem:(int)index;
- (void)tabBarLongPressedItem:(int)index;
- (void)tabBarSelectedChat:(int64_t)peerId;

@end

@protocol TGMainTabBarView <NSObject>

@property (nonatomic, weak) id<TGTabBarDelegate> tabDelegate;
@property (nonatomic) int selectedIndex;

- (void)setPresentation:(TGPresentation *)presentation;
- (void)setCallsTabHidden:(bool)hidden animated:(bool)animated;
- (void)setContactsTabHidden:(bool)hidden animated:(bool)animated;
- (void)setModernLayout:(bool)modernLayout animated:(bool)animated;
- (void)setProfileUser:(TGUser *)user;
- (void)setMissedCallsCount:(int)callsCount;
- (void)setUnreadCount:(int)unreadCount;
- (void)setUnreadArrowUp:(NSNumber *)arrowUp;
- (void)reloadDisplayOrder;
- (void)reloadChats;
- (void)layoutInContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset landscape:(bool)landscape;
- (void)layoutInContainerSize:(CGSize)containerSize keyboardHeight:(CGFloat)keyboardHeight;
- (UIView *)viewForRightmostTab;

@end

#ifdef __cplusplus
extern "C" {
#endif

NSString *TGMainTabsBadgeText(int count);

#ifdef __cplusplus
}
#endif
