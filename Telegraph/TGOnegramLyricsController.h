#import "../submodules/LegacyComponents/LegacyComponents/TGViewController.h"

@class TGPresentation;
@class TGMusicPlayerItem;

@interface TGOnegramLyricsView : UIView

@property (nonatomic, strong) UIFont *lineFont;
@property (nonatomic, strong) UIColor *lineColor;
@property (nonatomic, strong) UIColor *currentLineColor;
@property (nonatomic, strong) UIColor *passedLineColor;
@property (nonatomic, strong) UIColor *statusColor;
@property (nonatomic) UIEdgeInsets contentInset;
@property (nonatomic) CGFloat horizontalInset;
@property (nonatomic) bool active;
@property (nonatomic, copy) void (^itemChanged)(TGMusicPlayerItem *item);

- (instancetype)initWithFrame:(CGRect)frame darkBackground:(bool)darkBackground;
- (void)showActionsInView:(UIView *)view;

@end

@interface TGOnegramLyricsController : TGViewController

@property (nonatomic, strong) TGPresentation *presentation;

+ (void)presentFromController:(UIViewController *)controller presentation:(TGPresentation *)presentation;

@end
