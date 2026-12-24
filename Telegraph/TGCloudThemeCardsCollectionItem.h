#import "TGCollectionItem.h"

@class TGCloudTheme;
@class TGPresentationPallete;

FOUNDATION_EXPORT const CGFloat TGCloudThemeCardWidth;
FOUNDATION_EXPORT const CGFloat TGCloudThemeCardHeight;

@interface TGCloudThemeCardView : UIControl

@property (nonatomic, strong, readonly) TGCloudTheme *theme;
@property (nonatomic, copy) void (^menuRequested)(TGCloudThemeCardView *cardView);

- (void)setTheme:(TGCloudTheme *)theme title:(NSString *)title active:(bool)active pallete:(TGPresentationPallete *)pallete;

@end

@interface TGCloudThemeCard : NSObject

@property (nonatomic, strong, readonly) TGCloudTheme *theme;
@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, readonly) bool active;

- (instancetype)initWithTheme:(TGCloudTheme *)theme title:(NSString *)title active:(bool)active;

@end

@interface TGCloudThemeCardsCollectionItem : TGCollectionItem

@property (nonatomic, strong) NSArray *cards;
@property (nonatomic, copy) void (^pressed)(TGCloudTheme *theme);
@property (nonatomic, copy) void (^menuRequested)(TGCloudTheme *theme, UIView *sourceView);

@end
