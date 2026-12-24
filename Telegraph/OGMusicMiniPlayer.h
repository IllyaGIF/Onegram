#import <UIKit/UIKit.h>

@class TGPresentation;

@interface OGMusicMiniPlayer : UIView

@property (nonatomic, copy) void (^openPressed)(void);
@property (nonatomic, copy) void (^visibilityChanged)(bool visible);
@property (nonatomic, readonly) bool visible;

+ (CGFloat)height;

- (instancetype)initWithPresentation:(TGPresentation *)presentation;

@end
