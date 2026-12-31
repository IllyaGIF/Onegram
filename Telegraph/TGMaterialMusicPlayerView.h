#import <UIKit/UIKit.h>

@class TGPresentation;
@class TGMaterialMusicPlayerMiniView;
@class TGMusicPlayerItem;

@interface TGMaterialMusicPlayerView : UIView

@property (nonatomic, copy) void (^versionsPressed)(UIView *, CGRect);
@property (nonatomic, copy) void (^actionsPressed)(void);
@property (nonatomic, strong, readonly) TGMusicPlayerItem *currentItem;
@property (nonatomic, copy) void (^orderPressed)(void);
@property (nonatomic, copy) void (^sharePressed)(CGRect sourceRect);
@property (nonatomic, copy) void (^searchPressed)(void);
@property (nonatomic, copy) void (^itemLongPressed)(TGMusicPlayerItem *item, bool queued);
@property (nonatomic, copy) void (^dismissed)(void);

@property (nonatomic, assign) UIEdgeInsets safeAreaInset;
@property (nonatomic, readonly) CGRect actionsSourceRect;
@property (nonatomic, weak) TGMaterialMusicPlayerMiniView *transitionSource;

+ (bool)enabled;
+ (void)preload;
+ (void)prepareForPresentation;

- (instancetype)initWithFrame:(CGRect)frame presentation:(TGPresentation *)presentation;

- (void)toggleLyrics;
- (void)presentQueue;
- (void)cycleRate;
- (void)presentStyleEditor;
- (void)dismissAnimated:(bool)animated completion:(void (^)(void))completion;

@end
