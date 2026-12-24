#import <UIKit/UIKit.h>

#import "OGCurrentGlassView.h"

@class OGCurrentTabBar;

@interface OGCurrentTabBarItem : NSObject

@property (nonatomic, copy) NSString *title;
@property (nonatomic, retain) UIImage *image;
@property (nonatomic, retain) UIImage *selectedImage;
@property (nonatomic, retain) UIView *iconView;
@property (nonatomic, retain) UIView *selectedIconView;
@property (nonatomic, copy) NSString *badge;

@end

@protocol OGCurrentTabBarDelegate <NSObject>

- (void)currentTabBar:(OGCurrentTabBar *)tabBar didSelectItemAtIndex:(NSUInteger)index;
- (void)currentTabBar:(OGCurrentTabBar *)tabBar didLongPressItemAtIndex:(NSUInteger)index;

@end

@interface OGCurrentTabBar : UIView

@property (nonatomic, assign) id<OGCurrentTabBarDelegate> delegate;
@property (nonatomic, copy) NSArray *items;
@property (nonatomic) NSInteger selectedIndex;
@property (nonatomic) BOOL compact;
@property (nonatomic) BOOL systemLayout;
@property (nonatomic) BOOL liftEnabled;
@property (nonatomic) BOOL dark;
@property (nonatomic) OGCurrentGlassLevel glassLevel;
@property (nonatomic) BOOL sharpBackdrop;
@property (nonatomic, retain) UIColor *titleColor;
@property (nonatomic, retain) UIColor *selectedTitleColor;
@property (nonatomic, retain) UIFont *titleFont;
@property (nonatomic, retain) UIFont *selectedTitleFont;
@property (nonatomic, retain) UIFont *badgeFont;

- (void)setSelectedIndex:(NSInteger)selectedIndex animated:(BOOL)animated;
- (void)reloadItems;
- (CGFloat)barHeight;
- (CGRect)frameForItemAtIndex:(NSUInteger)index;
- (UIView *)viewForItemAtIndex:(NSUInteger)index;

@end
