#import <UIKit/UIKit.h>

#import "OGCurrentGlassView.h"

@class OGCurrentFolderTabs;

@interface OGCurrentFolderTab : NSObject

@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *badge;
@property (nonatomic) BOOL badgeAccent;

@end

@protocol OGCurrentFolderTabsDelegate <NSObject>

- (void)currentFolderTabs:(OGCurrentFolderTabs *)folderTabs didSelectTabAtIndex:(NSUInteger)index;
- (void)currentFolderTabs:(OGCurrentFolderTabs *)folderTabs didLongPressTabAtIndex:(NSUInteger)index;

@end

FOUNDATION_EXPORT const CGFloat OGCurrentFolderTabsHeight;
FOUNDATION_EXPORT const CGFloat OGCurrentFolderTabsSideInset;
FOUNDATION_EXPORT const CGFloat OGCurrentFolderTabsTopSpacing;
FOUNDATION_EXPORT const CGFloat OGCurrentFolderTabsBottomSpacing;

FOUNDATION_EXPORT NSArray *OGCurrentFolderTabsFillSlotWidths(NSArray *itemWidths, CGFloat availableWidth, CGFloat paddingAllowance);

@interface OGCurrentFolderTabs : UIView

@property (nonatomic, assign) id<OGCurrentFolderTabsDelegate> delegate;
@property (nonatomic, readonly) OGCurrentGlassView *glassView;
@property (nonatomic, copy) NSArray *tabs;
@property (nonatomic, readonly) NSInteger selectedIndex;
@property (nonatomic) BOOL dark;
@property (nonatomic, retain) UIColor *titleColor;
@property (nonatomic, retain) UIColor *badgeAccentColor;
@property (nonatomic, retain) UIColor *badgeInactiveColor;
@property (nonatomic, retain) UIColor *badgeTextColor;
@property (nonatomic, retain) UIFont *titleFont;
@property (nonatomic, retain) UIFont *badgeFont;
@property (nonatomic) BOOL connected;
@property (nonatomic, retain) UIColor *segmentColor;
@property (nonatomic, retain) UIColor *selectedSegmentColor;
@property (nonatomic, retain) UIColor *selectedTitleColor;

- (void)setTabs:(NSArray *)tabs selectedIndex:(NSInteger)selectedIndex animated:(BOOL)animated;
- (void)setSelectedIndex:(NSInteger)selectedIndex animated:(BOOL)animated;
- (void)setSwitchProgress:(CGFloat)progress targetIndex:(NSInteger)targetIndex duration:(NSTimeInterval)duration;
- (CGRect)frameForTabAtIndex:(NSUInteger)index;

@end
