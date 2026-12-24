#import <UIKit/UIKit.h>

@class TGPresentation;
@class TGMaterialMusicPlayerMiniView;

@interface TGMaterialMusicPlayerView : UIView

@property (nonatomic, copy) void (^versionsPressed)(UIView *, CGRect);
@property (nonatomic, copy) void (^actionsPressed)(void);
@property (nonatomic, copy) void (^dismissed)(void);

@property (nonatomic, assign) UIEdgeInsets safeAreaInset;
@property (nonatomic, readonly) CGRect actionsSourceRect;
@property (nonatomic, weak) TGMaterialMusicPlayerMiniView *transitionSource;

+ (bool)enabled;
+ (void)preload;
+ (void)prepareForPresentation;

- (instancetype)initWithFrame:(CGRect)frame presentation:(TGPresentation *)presentation;

- (void)dismissAnimated:(bool)animated completion:(void (^)(void))completion;

@end
