#import <UIKit/UIKit.h>

@class TGPresentation;
@class TGMusicPlayerStatus;

@interface TGMaterialMusicPlayerMiniView : UIView

@property (nonatomic, copy) void (^openPressed)(void);
@property (nonatomic, copy) void (^visibilityChanged)(bool visible);

@property (nonatomic, readonly) bool visible;
@property (nonatomic, readonly) CGRect cardFrame;
@property (nonatomic, readonly) CGFloat cardRadius;
@property (nonatomic, readonly) UIColor *cardColor;

+ (CGFloat)cardHeight;
+ (CGFloat)reservedHeight;
+ (bool)enabled;
+ (bool)handlesStatus:(TGMusicPlayerStatus *)status;

- (instancetype)initWithPresentation:(TGPresentation *)presentation;
- (instancetype)initPreviewWithPresentation:(TGPresentation *)presentation;

- (void)setPresentation:(TGPresentation *)presentation;
- (void)setStatus:(TGMusicPlayerStatus *)status;
- (void)setHostFactor:(CGFloat)factor;
- (void)setTransitionHidden:(bool)hidden;

@end
