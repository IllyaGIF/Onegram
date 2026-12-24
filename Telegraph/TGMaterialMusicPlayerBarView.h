#import <UIKit/UIKit.h>

@class TGPresentation;
@class TGMusicPlayerStatus;

@interface TGMaterialMusicPlayerBarView : UIView

@property (nonatomic, copy) void (^openPressed)(void);
@property (nonatomic, copy) void (^closePressed)(void);

+ (CGFloat)height;
+ (bool)handlesStatus:(TGMusicPlayerStatus *)status;

- (void)setPresentation:(TGPresentation *)presentation;
- (void)setStatus:(TGMusicPlayerStatus *)status;

@end
